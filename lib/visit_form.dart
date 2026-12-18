import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

class VisitForm extends StatefulWidget {
  const VisitForm({super.key, required this.onSave});
  final Future<void> Function(String, String, String, File?) onSave;
  @override
  State<VisitForm> createState() => _VisitFormState();
}

class _VisitFormState extends State<VisitForm> {
  final form = GlobalKey<FormState>();
  final shop = TextEditingController();
  final note = TextEditingController();
  String? outcome;
  bool saving = false;
  bool picking = false;
  File? photo;

  Future<void> pick(ImageSource source) async {
    if (picking || saving) return;
    FocusScope.of(context).unfocus();
    setState(() => picking = true);
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 80,
        requestFullMetadata: false,
      );
      if (mounted && picked != null) setState(() => photo = File(picked.path));
    } catch (error) {
      if (!mounted) return;
      final denied =
          error is PlatformException &&
          (error.code.contains('denied') || error.code.contains('restricted'));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            denied
                ? 'Photo access denied. Check app permissions in Settings.'
                : 'Could not open the photo. Try the camera or gallery again.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  @override
  void dispose() {
    shop.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (saving || !form.currentState!.validate()) return;
    setState(() => saving = true);
    try {
      await widget.onSave(shop.text, outcome!, note.text, photo);
    } catch (_) {
      if (!mounted) return;
      setState(() => saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not save on this phone. Check storage and try again.',
          ),
        ),
      );
      return;
    }
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: Scaffold(
      appBar: AppBar(title: const Text('Log a visit')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Form(
              key: form,
              child: ListView(
                padding: const EdgeInsets.all(20),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  TextFormField(
                    controller: shop,
                    enabled: !saving,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Shop name',
                      prefixIcon: Icon(Icons.storefront_outlined),
                    ),
                    validator:
                        (s) =>
                            s == null || s.trim().isEmpty
                                ? 'Enter a shop name'
                                : null,
                  ),
                  const SizedBox(height: 22),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Outcome',
                      prefixIcon: Icon(Icons.fact_check_outlined),
                    ),
                    items: [
                      for (final label in [
                        'Order placed',
                        'Follow up',
                        'No order',
                        'Shop closed',
                      ])
                        DropdownMenuItem(value: label, child: Text(label)),
                    ],
                    onChanged: saving ? null : (value) => outcome = value,
                    validator:
                        (value) => value == null ? 'Choose an outcome' : null,
                  ),
                  const SizedBox(height: 22),
                  TextFormField(
                    controller: note,
                    enabled: !saving,
                    minLines: 4,
                    maxLines: 8,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Note (optional)',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Shop-front photo (optional)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  if (photo != null) ShopPhoto(file: photo!),
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed:
                            saving || picking
                                ? null
                                : () => pick(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: Text(photo == null ? 'Take photo' : 'Retake'),
                      ),
                      OutlinedButton.icon(
                        onPressed:
                            saving || picking
                                ? null
                                : () => pick(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Gallery'),
                      ),
                      if (photo != null)
                        IconButton(
                          tooltip: 'Remove photo',
                          onPressed:
                              saving || picking
                                  ? null
                                  : () => setState(() => photo = null),
                          icon: const Icon(Icons.delete_outline),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: saving || picking ? null : submit,
                    child: Text(saving ? 'Saving…' : 'Save visit'),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Saved on this phone first. Sync retries automatically.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class ShopPhoto extends StatelessWidget {
  const ShopPhoto({super.key, required this.file});
  final File file;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: Image.file(
      file,
      width: double.infinity,
      height: 180,
      fit: BoxFit.contain,
      cacheWidth: 800,
      semanticLabel: 'Shop front',
      errorBuilder: (_, error, stack) => const Text('Photo unavailable'),
    ),
  );
}
