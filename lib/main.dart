import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geofence_service/geofence_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart' as geo;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:webview_flutter/webview_flutter.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await NotificationService.init();
  runApp(const ReminderApp());
}

class ReminderApp extends StatelessWidget {
  const ReminderApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Forgotten Reminders',
      theme: ThemeData(
        primarySwatch: Colors.indigo,
        useMaterial3: true,
      ),
      home: const ReminderHomeScreen(),
    );
  }
}

// ----------------------------------------
// NOTIFICATION SERVICE
// ----------------------------------------
class NotificationService {
  static final FlutterLocalNotificationsPlugin _notificationsPlugin = FlutterLocalNotificationsPlugin();

  static Future<void> init() async {
    const AndroidInitializationSettings initializationSettingsAndroid = AndroidInitializationSettings('@mipmap/ic_launcher');
    const DarwinInitializationSettings initializationSettingsIOS = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    const InitializationSettings initializationSettings = InitializationSettings(
      android: initializationSettingsAndroid,
      iOS: initializationSettingsIOS,
    );
    await _notificationsPlugin.initialize(settings: initializationSettings);
  }

  static Future<void> showNotification(String title, String body) async {
    const AndroidNotificationDetails androidPlatformChannelSpecifics = AndroidNotificationDetails(
      'geofence_reminders', 'Geofence Reminders',
      channelDescription: 'Notifications for location reminders',
      importance: Importance.max, priority: Priority.high,
    );
    const NotificationDetails platformChannelSpecifics = NotificationDetails(
      android: androidPlatformChannelSpecifics,
      iOS: DarwinNotificationDetails(),
    );
    await _notificationsPlugin.show(
      id: DateTime.now().millisecond, title: title, body: body, notificationDetails: platformChannelSpecifics,
    );
  }
}

// ----------------------------------------
// MODELS & STORAGE
// ----------------------------------------
class Reminder {
  final String id;
  final String text;
  final double latitude;
  final double longitude;
  final double radius;

  Reminder({required this.id, required this.text, required this.latitude, required this.longitude, required this.radius});

  Map<String, dynamic> toJson() => {'id': id, 'text': text, 'latitude': latitude, 'longitude': longitude, 'radius': radius};

  factory Reminder.fromJson(Map<String, dynamic> json) => Reminder(
    id: json['id'], text: json['text'], latitude: json['latitude'], longitude: json['longitude'], radius: json['radius']
  );
}

class StorageService {
  static const String _key = 'reminders';

  static Future<List<Reminder>> getReminders() async {
    final prefs = await SharedPreferences.getInstance();
    final String? data = prefs.getString(_key);
    if (data == null) return [];
    return (jsonDecode(data) as List).map((e) => Reminder.fromJson(e)).toList();
  }

  static Future<void> saveReminders(List<Reminder> reminders) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(reminders.map((e) => e.toJson()).toList()));
  }
}

// ----------------------------------------
// UI: HOME SCREEN
// ----------------------------------------
class ReminderHomeScreen extends StatefulWidget {
  const ReminderHomeScreen({super.key});

  @override
  State<ReminderHomeScreen> createState() => _ReminderHomeScreenState();
}

class _ReminderHomeScreenState extends State<ReminderHomeScreen> {
  List<Reminder> _reminders = [];
  
  final _geofenceService = GeofenceService.instance.setup(
    interval: 5000,
    accuracy: 100,
    geofenceRadiusSortType: GeofenceRadiusSortType.DESC,
  );

  @override
  void initState() {
    super.initState();
    _initApp();
  }

  Future<void> _initApp() async {
    await [Permission.location, Permission.locationAlways, Permission.notification].request();
    await _loadReminders();
    _setupGeofenceListeners();
  }

  Future<void> _loadReminders() async {
    final reminders = await StorageService.getReminders();
    setState(() => _reminders = reminders);
    _syncGeofences();
  }

  void _syncGeofences() {
    _geofenceService.clearGeofenceList();
    for (var r in _reminders) {
      _geofenceService.addGeofenceList([
        Geofence(
          id: r.id, latitude: r.latitude, longitude: r.longitude,
          radius: [GeofenceRadius(id: 'radius_${r.id}', length: r.radius)],
          data: r.text, // Store the reminder text to display on trigger
        )
      ]);
    }
    
    if (_reminders.isNotEmpty) {
      _geofenceService.start().catchError((error) => debugPrint('Geofence error: $error'));
    } else {
      _geofenceService.stop();
    }
  }

  void _setupGeofenceListeners() {
    _geofenceService.addGeofenceStatusChangeListener((geofence, radius, status, location) async {
      if (status == GeofenceStatus.ENTER) {
        await NotificationService.showNotification("📍 Location Reminder", geofence.data.toString());
      }
    });
  }

  Future<void> _deleteReminder(String id) async {
    _reminders.removeWhere((r) => r.id == id);
    await StorageService.saveReminders(_reminders);
    _loadReminders();
  }

  Future<void> _sendTestNotification() async {
    await NotificationService.showNotification(
      'Test Notification',
      'If you can see this, local notifications are working.',
    );

    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Test notification sent.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Forgotten Reminders'),
        actions: [
          IconButton(
            tooltip: 'Test Notification Now',
            icon: const Icon(Icons.notifications_active_outlined),
            onPressed: _sendTestNotification,
          ),
        ],
      ),
      body: _reminders.isEmpty
          ? const Center(child: Text('No location reminders set.', style: TextStyle(fontSize: 16)))
          : ListView.builder(
              itemCount: _reminders.length,
              itemBuilder: (context, index) {
                final r = _reminders[index];
                return Dismissible(
                  key: Key(r.id),
                  background: Container(color: Colors.red, alignment: Alignment.centerRight, child: const Padding(padding: EdgeInsets.all(16), child: Icon(Icons.delete, color: Colors.white))),
                  onDismissed: (_) => _deleteReminder(r.id),
                  child: ListTile(
                    leading: const Icon(Icons.location_on, color: Colors.red),
                    title: Text(r.text, style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('Triggers at ${r.radius.toInt()}m away'),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_location_alt),
        label: const Text('Add Reminder'),
        onPressed: () async {
          final added = await Navigator.push(context, MaterialPageRoute(builder: (context) => const AddReminderScreen()));
          if (added == true) _loadReminders();
        },
      ),
    );
  }
}

// ----------------------------------------
// UI: ADD REMINDER SCREEN
// ----------------------------------------
class AddReminderScreen extends StatefulWidget {
  const AddReminderScreen({super.key});

  @override
  State<AddReminderScreen> createState() => _AddReminderScreenState();
}

class _AddReminderScreenState extends State<AddReminderScreen> {
  static const LatLng _indiaCenter = LatLng(20.5937, 78.9629);

  final TextEditingController _textController = TextEditingController();
  final TextEditingController _latitudeController = TextEditingController();
  final TextEditingController _longitudeController = TextEditingController();
  LatLng? _selectedLocation;
  final GlobalKey<OpenLayersMapPickerState> _openLayersMapKey = GlobalKey<OpenLayersMapPickerState>();
  double _radius = 200;
  bool _useManualCoordinates = false;
  bool _isFetchingLocation = false;

  bool get _supportsOpenLayersWebView {
    if (kIsWeb) {
      return false;
    }

    return defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;
  }

  @override
  void dispose() {
    _textController.dispose();
    _latitudeController.dispose();
    _longitudeController.dispose();
    super.dispose();
  }

  bool _trySetManualLocation() {
    final lat = double.tryParse(_latitudeController.text.trim());
    final lon = double.tryParse(_longitudeController.text.trim());

    if (lat == null || lon == null || lat < -90 || lat > 90 || lon < -180 || lon > 180) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter valid latitude (-90 to 90) and longitude (-180 to 180).')),
      );
      return false;
    }

    final location = LatLng(lat, lon);
    setState(() => _selectedLocation = location);
    return true;
  }

  void _syncInputsFromLocation(LatLng latLng) {
    _latitudeController.text = latLng.latitude.toStringAsFixed(6);
    _longitudeController.text = latLng.longitude.toStringAsFixed(6);
  }

  Future<void> _useCurrentLocation() async {
    setState(() => _isFetchingLocation = true);
    try {
      final serviceEnabled = await geo.Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Location services are disabled. Please enable GPS.')),
          );
        }
        return;
      }

      var permission = await geo.Geolocator.checkPermission();
      if (permission == geo.LocationPermission.denied) {
        permission = await geo.Geolocator.requestPermission();
      }

      if (permission == geo.LocationPermission.denied || permission == geo.LocationPermission.deniedForever) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Location permission is required to fetch current location.')),
          );
        }
        return;
      }

      final position = await geo.Geolocator.getCurrentPosition(
        locationSettings: const geo.LocationSettings(accuracy: geo.LocationAccuracy.high),
      );
      final current = LatLng(position.latitude, position.longitude);

      if (!mounted) {
        return;
      }

      setState(() {
        _selectedLocation = current;
      });
      _syncInputsFromLocation(current);
      _openLayersMapKey.currentState?.setSelection(current);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not get current location. Please try again.')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isFetchingLocation = false);
      }
    }
  }

  void _save() async {
    if (_useManualCoordinates && !_trySetManualLocation()) {
      return;
    }

    if (_textController.text.isEmpty || _selectedLocation == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please add a reminder and choose a location.')),
      );
      return;
    }

    final reminders = await StorageService.getReminders();
    reminders.add(Reminder(
      id: const Uuid().v4(),
      text: _textController.text,
      latitude: _selectedLocation!.latitude,
      longitude: _selectedLocation!.longitude,
      radius: _radius,
    ));

    await StorageService.saveReminders(reminders);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Set Location Reminder'),
        actions: [IconButton(icon: const Icon(Icons.check), onPressed: _save)],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: TextField(
              controller: _textController,
              decoration: const InputDecoration(
                labelText: 'What do you want to be reminded about?',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.edit_note),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            child: Row(
              children: [
                const Icon(Icons.radar),
                const SizedBox(width: 8),
                const Text('Distance:'),
                Expanded(
                  child: Slider(
                    min: 100,
                    max: 1000,
                    divisions: 18,
                    label: '${_radius.toInt()}m',
                    value: _radius,
                    onChanged: (val) {
                      setState(() => _radius = val);
                      _openLayersMapKey.currentState?.updateRadius(val);
                    },
                  ),
                ),
                Text('${_radius.toInt()}m', style: const TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16.0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Notification triggers when you enter this distance.', style: TextStyle(color: Colors.grey)),
            ),
          ),
          const Divider(),
          SwitchListTile(
            title: const Text('Use manual latitude/longitude'),
            subtitle: const Text('Enable this to save reminders without using the map. You can still auto-fill from GPS.'),
            value: _useManualCoordinates,
            onChanged: (value) => setState(() => _useManualCoordinates = value),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: _isFetchingLocation ? null : _useCurrentLocation,
                icon: _isFetchingLocation
                    ? const SizedBox(
                        height: 16,
                        width: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.my_location),
                label: Text(_isFetchingLocation ? 'Getting current location...' : 'Use Current Location'),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _latitudeController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                    decoration: const InputDecoration(
                      labelText: 'Latitude',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _longitudeController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                    decoration: const InputDecoration(
                      labelText: 'Longitude',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  onPressed: () {
                    final success = _trySetManualLocation();
                    if (!success) {
                      return;
                    }

                    final selected = _selectedLocation;
                    if (selected == null) {
                      return;
                    }

                    _openLayersMapKey.currentState?.setSelection(selected);
                  },
                  child: const Text('Set'),
                ),
              ],
            ),
          ),
          if (!_useManualCoordinates)
            const Padding(
              padding: EdgeInsets.all(8.0),
              child: Text('Tap on the map to set the reminder zone (India-focused view).', style: TextStyle(color: Colors.grey)),
            ),
          if (!_useManualCoordinates)
            Expanded(
              child: _supportsOpenLayersWebView
                  ? OpenLayersMapPicker(
                      key: _openLayersMapKey,
                      initialLocation: _selectedLocation,
                      radius: _radius,
                      onLocationSelected: (latLng) {
                        setState(() => _selectedLocation = latLng);
                        _syncInputsFromLocation(latLng);
                      },
                    )
                  : FlutterMap(
                      options: MapOptions(
                        initialCenter: _indiaCenter,
                        initialZoom: 5.0,
                        onTap: (tapPosition, latLng) {
                          setState(() => _selectedLocation = latLng);
                          _syncInputsFromLocation(latLng);
                        },
                      ),
                      children: [
                        TileLayer(
                          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.example.forgotten',
                        ),
                        if (_selectedLocation != null)
                          CircleLayer(
                            circles: [
                              CircleMarker(
                                point: _selectedLocation!,
                                radius: _radius,
                                useRadiusInMeter: true,
                                color: Colors.blue.withValues(alpha: 0.3),
                                borderColor: Colors.blue,
                                borderStrokeWidth: 2,
                              ),
                            ],
                          ),
                        if (_selectedLocation != null)
                          MarkerLayer(
                            markers: [
                              Marker(
                                point: _selectedLocation!,
                                width: 40,
                                height: 40,
                                child: const Icon(Icons.location_pin, color: Colors.red, size: 40),
                              ),
                            ],
                          ),
                      ],
                    ),
            ),
          if (!_supportsOpenLayersWebView)
            const Padding(
              padding: EdgeInsets.all(8.0),
              child: Text(
                'OpenLayers is enabled on Android/iOS. Using OSM fallback on this platform.',
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}

class OpenLayersMapPicker extends StatefulWidget {
  final LatLng? initialLocation;
  final double radius;
  final ValueChanged<LatLng> onLocationSelected;

  const OpenLayersMapPicker({
    super.key,
    required this.initialLocation,
    required this.radius,
    required this.onLocationSelected,
  });

  @override
  State<OpenLayersMapPicker> createState() => OpenLayersMapPickerState();
}

class OpenLayersMapPickerState extends State<OpenLayersMapPicker> {
  late final WebViewController _controller;
  bool _isPageReady = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(
        'FlutterMapChannel',
        onMessageReceived: (message) {
          try {
            final payload = jsonDecode(message.message) as Map<String, dynamic>;
            final lat = (payload['lat'] as num).toDouble();
            final lon = (payload['lon'] as num).toDouble();
            widget.onLocationSelected(LatLng(lat, lon));
          } catch (_) {
            // Ignore malformed JavaScript bridge messages.
          }
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            _isPageReady = true;
            _syncSelectionAndRadius();
          },
        ),
      )
      ..loadFlutterAsset('assets/openlayers_picker.html');
  }

  @override
  void didUpdateWidget(covariant OpenLayersMapPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isPageReady) {
      return;
    }

    final radiusChanged = oldWidget.radius != widget.radius;
    final locationChanged = oldWidget.initialLocation?.latitude != widget.initialLocation?.latitude ||
        oldWidget.initialLocation?.longitude != widget.initialLocation?.longitude;

    if (radiusChanged || locationChanged) {
      _syncSelectionAndRadius();
    }
  }

  void updateRadius(double radius) {
    if (!_isPageReady) {
      return;
    }

    _controller.runJavaScript('window.setRadius(${radius.toStringAsFixed(2)});');
  }

  void setSelection(LatLng latLng) {
    if (!_isPageReady) {
      return;
    }

    _controller.runJavaScript(
      'window.setSelection(${latLng.latitude.toStringAsFixed(7)}, ${latLng.longitude.toStringAsFixed(7)});',
    );
  }

  void _syncSelectionAndRadius() {
    _controller.runJavaScript('window.setRadius(${widget.radius.toStringAsFixed(2)});');

    final location = widget.initialLocation;
    if (location == null) {
      return;
    }

    _controller.runJavaScript(
      'window.setSelection(${location.latitude.toStringAsFixed(7)}, ${location.longitude.toStringAsFixed(7)});',
    );
  }

  @override
  Widget build(BuildContext context) {
    return WebViewWidget(controller: _controller);
  }
}
