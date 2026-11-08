import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/repository.dart';
import 'widgets.dart';

/// Henüz yüklenmemiş, seçilmiş dosya
class AttachmentDraft {
  final Uint8List bytes;
  final String name;
  final String mime;
  const AttachmentDraft(this.bytes, this.name, this.mime);
  bool get isImage => mime.startsWith('image/');
}

String _mimeFor(String name) {
  final n = name.toLowerCase();
  if (n.endsWith('.pdf')) return 'application/pdf';
  if (n.endsWith('.png')) return 'image/png';
  if (n.endsWith('.webp')) return 'image/webp';
  if (n.endsWith('.heic')) return 'image/heic';
  return 'image/jpeg';
}

/// Kamera / galeri / PDF seçimi. Fotoğraflar 1600px ve %70 kaliteye sıkıştırılır.
Future<AttachmentDraft?> pickAttachment(BuildContext context) async {
  final source = await showModalBottomSheet<String>(
    context: context,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Text('Dekont / Belge Ekle', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        ),
        if (!kIsWeb)
          ListTile(
            leading: const CircleIcon(Icons.photo_camera_outlined, color: AppColors.blue, size: 40),
            title: const Text('Fotoğraf Çek'),
            onTap: () => Navigator.pop(c, 'camera'),
          ),
        ListTile(
          leading: const CircleIcon(Icons.photo_library_outlined, color: AppColors.green, size: 40),
          title: const Text('Galeriden Resim Seç'),
          onTap: () => Navigator.pop(c, 'gallery'),
        ),
        ListTile(
          leading: const CircleIcon(Icons.picture_as_pdf_outlined, color: AppColors.red, size: 40),
          title: const Text('PDF Dekont Seç'),
          subtitle: Text('En fazla ${maxAttachmentBytes ~/ (1024 * 1024)} MB'),
          onTap: () => Navigator.pop(c, 'pdf'),
        ),
        const SizedBox(height: 12),
      ]),
    ),
  );
  if (source == null) return null;

  try {
    if (source == 'pdf') {
      final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['pdf']);
      if (files.isEmpty) return null;
      final f = files.first;
      final bytes = await f.readAsBytes();
      if (bytes.length > maxAttachmentBytes) {
        if (context.mounted) showSnack(context, 'PDF çok büyük (en fazla 4 MB)', error: true);
        return null;
      }
      return AttachmentDraft(bytes, f.name, 'application/pdf');
    }
    final img = await ImagePicker().pickImage(
      source: source == 'camera' ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 70,
    );
    if (img == null) return null;
    final bytes = await img.readAsBytes();
    if (bytes.length > maxAttachmentBytes) {
      if (context.mounted) showSnack(context, 'Resim çok büyük', error: true);
      return null;
    }
    final name = img.name.isEmpty ? 'dekont.jpg' : img.name;
    return AttachmentDraft(bytes, name, img.mimeType ?? _mimeFor(name));
  } catch (e) {
    if (context.mounted) showSnack(context, 'Dosya seçilemedi: $e', error: true);
    return null;
  }
}

/// Seçili dosyaları yükler ve kimliklerini döndürür.
Future<List<String>> uploadDrafts(Repository repo, List<AttachmentDraft> drafts, {String? unitId}) async {
  final ids = <String>[];
  for (final d in drafts) {
    ids.add(await repo.uploadAttachment(bytes: d.bytes, name: d.name, mime: d.mime, unitId: unitId));
  }
  return ids;
}

/// Formlarda kullanılan "Dekont ekle" alanı
class AttachmentPickerField extends StatelessWidget {
  const AttachmentPickerField({super.key, required this.drafts, required this.onChanged, this.label = 'Dekont / Resim Ekle'});
  final List<AttachmentDraft> drafts;
  final ValueChanged<List<AttachmentDraft>> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final d in drafts)
            Chip(
              avatar: d.isImage
                  ? ClipRRect(borderRadius: BorderRadius.circular(4), child: Image.memory(d.bytes, width: 24, height: 24, fit: BoxFit.cover))
                  : const Icon(Icons.picture_as_pdf, color: AppColors.red, size: 20),
              label: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 160),
                child: Text(d.name, overflow: TextOverflow.ellipsis),
              ),
              onDeleted: () => onChanged([...drafts]..remove(d)),
            ),
        ]),
        if (drafts.length < 5)
          OutlinedButton.icon(
            icon: const Icon(Icons.attach_file),
            label: Text(label),
            onPressed: () async {
              final d = await pickAttachment(context);
              if (d != null) onChanged([...drafts, d]);
            },
          ),
      ]);
}

/// Kayıtlı ekleri gösterir; dokununca açar.
class AttachmentList extends ConsumerWidget {
  const AttachmentList({super.key, required this.ids});
  final List<String> ids;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ids.isEmpty) return const SizedBox.shrink();
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (var i = 0; i < ids.length; i++)
        ActionChip(
          avatar: const Icon(Icons.receipt_long, size: 18, color: AppColors.blue),
          label: Text(ids.length == 1 ? 'Dekontu Görüntüle' : 'Dekont ${i + 1}'),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AttachmentViewer(id: ids[i]))),
        ),
    ]);
  }
}

class AttachmentViewer extends ConsumerStatefulWidget {
  const AttachmentViewer({super.key, required this.id});
  final String id;
  @override
  ConsumerState<AttachmentViewer> createState() => _AttachmentViewerState();
}

class _AttachmentViewerState extends ConsumerState<AttachmentViewer> {
  late final Future<(Attachment?, Uint8List)> _load = () async {
    final repo = ref.read(repositoryProvider);
    final info = await repo.attachmentInfo(widget.id);
    final bytes = await repo.downloadAttachment(widget.id);
    return (info, bytes);
  }();

  @override
  Widget build(BuildContext context) => FutureBuilder<(Attachment?, Uint8List)>(
        future: _load,
        builder: (context, snap) {
          final info = snap.data?.$1;
          final bytes = snap.data?.$2;
          return Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(
              backgroundColor: Colors.black,
              title: Text(info?.name ?? 'Dekont', style: const TextStyle(fontSize: 16)),
              actions: [
                if (bytes != null && info != null)
                  IconButton(
                    tooltip: 'Paylaş / İndir',
                    icon: const Icon(Icons.ios_share),
                    onPressed: () => SharePlus.instance.share(ShareParams(
                      files: [XFile.fromData(bytes, mimeType: info.mime, name: info.name)],
                      fileNameOverrides: [info.name],
                    )),
                  ),
              ],
            ),
            body: () {
              if (snap.hasError) {
                return Center(child: Text('Dosya açılamadı\n${snap.error}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)));
              }
              if (bytes == null) return const Center(child: CircularProgressIndicator());
              if (info?.isPdf ?? false) {
                return PdfPreview(
                  build: (_) async => bytes,
                  canChangeOrientation: false,
                  canChangePageFormat: false,
                  canDebug: false,
                  pdfFileName: info!.name,
                );
              }
              return InteractiveViewer(maxScale: 6, child: Center(child: Image.memory(bytes)));
            }(),
          );
        },
      );
}
