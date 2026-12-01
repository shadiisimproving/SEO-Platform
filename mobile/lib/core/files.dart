import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';

/// A file the person picked to upload (keyword lists, CSV exports, a photo for a note).
class PickedFile {
  PickedFile(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
  MultipartFile get part => MultipartFile.fromBytes(bytes, filename: name);
}

/// Opens the phone's file picker. [extensions] like ['csv', 'txt', 'xlsx']; null = any file.
Future<List<PickedFile>> pickFiles({List<String>? extensions, bool many = false, bool images = false}) async {
  final type = images ? FileType.image : (extensions == null ? FileType.any : FileType.custom);
  final ext = images ? null : extensions;
  final files = many
      ? await FilePicker.pickFiles(type: type, allowedExtensions: ext)
      : [?await FilePicker.pickFile(type: type, allowedExtensions: ext)];
  return [for (final f in files) PickedFile(f.name, await f.readAsBytes())];
}

/// Downloads a file from the server (an export, an attachment, the transcripts of a batch) and hands it to the phone:
/// on Android the share sheet (save to Files, send by mail…); on the web (iPhone) the browser opens it with the same sign-in.
Future<void> downloadFile(String path, {Map<String, Object?>? query, required String filename, String method = 'GET', Object? body}) async {
  if (kIsWeb && method == 'GET') {
    await launchUrl(Uri.parse(Api.instance.address(path, query)), webOnlyWindowName: '_blank');
    return;
  }
  final data = await Api.instance.bytes(path, query: query, method: method, body: body);
  await SharePlus.instance.share(ShareParams(files: [XFile.fromData(Uint8List.fromList(data), name: filename)], fileNameOverrides: [filename]));
}

/// Opens a web page (a ranking page, a competitor's page, LinkedIn to post) in the phone's browser.
Future<void> openLink(String url) async {
  final uri = Uri.tryParse(url.startsWith('http') ? url : 'https://$url');
  if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// Copies text to share it elsewhere (a draft post, a tagged link).
Future<void> shareText(String text) => SharePlus.instance.share(ShareParams(text: text));
