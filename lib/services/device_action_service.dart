import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

class DeviceActionCommand {
  final String action; // open_app, call, whatsapp, flashlight_on, flashlight_off, camera, youtube, google, maps, settings
  final String target;
  final String text;

  const DeviceActionCommand({
    required this.action,
    this.target = '',
    this.text = '',
  });
}

/// Executes native Android Siri-like actions via MethodChannel:
/// opening apps, calling contacts/numbers, sending WhatsApp messages,
/// toggling flashlight, opening camera/YouTube/Maps/Settings.
class DeviceActionService {
  static const _channel = MethodChannel('com.neroband/device_actions');

  Future<bool> execute(DeviceActionCommand cmd) async {
    try {
      switch (cmd.action.toLowerCase()) {
        case 'open_app':
          return await _channel.invokeMethod<bool>('openApp', {
                'name': cmd.target,
              }) ??
              false;

        case 'call':
          await [Permission.contacts, Permission.phone].request();
          return await _channel.invokeMethod<bool>('call', {
                'target': cmd.target,
              }) ??
              false;

        case 'whatsapp':
          await Permission.contacts.request();
          return await _channel.invokeMethod<bool>('sendWhatsApp', {
                'target': cmd.target,
                'text': cmd.text,
              }) ??
              false;

        case 'flashlight_on':
          return await _channel.invokeMethod<bool>('toggleFlashlight', {
                'on': true,
              }) ??
              false;

        case 'flashlight_off':
          return await _channel.invokeMethod<bool>('toggleFlashlight', {
                'on': false,
              }) ??
              false;

        case 'camera':
          await Permission.camera.request();
          return await _channel.invokeMethod<bool>('openCamera') ?? false;

        case 'youtube':
          return await _channel.invokeMethod<bool>('searchYouTube', {
                'query': cmd.target.isNotEmpty ? cmd.target : cmd.text,
              }) ??
              false;

        case 'google':
          return await _channel.invokeMethod<bool>('searchGoogle', {
                'query': cmd.target.isNotEmpty ? cmd.target : cmd.text,
              }) ??
              false;

        case 'maps':
          return await _channel.invokeMethod<bool>('openMaps', {
                'query': cmd.target.isNotEmpty ? cmd.target : cmd.text,
              }) ??
              false;

        case 'settings':
          return await _channel.invokeMethod<bool>('openSettings', {
                'section': cmd.target,
              }) ??
              false;

        default:
          return false;
      }
    } catch (_) {
      return false;
    }
  }
}
