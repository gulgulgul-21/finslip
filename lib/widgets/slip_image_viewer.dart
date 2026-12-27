import 'dart:io';

import 'package:material_ui/material_ui.dart';

class SlipImageViewer extends StatelessWidget {
  final String imagePath;
  final String? title;
  final String? subtitle;
  final String? rawOcrText;

  const SlipImageViewer({
    super.key,
    required this.imagePath,
    this.title,
    this.subtitle,
    this.rawOcrText,
  });

  @override
  Widget build(BuildContext context) {
    final file = File(imagePath);
    final exists = imagePath.isNotEmpty && file.existsSync();

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title ?? 'สลิปธนาคาร / Bank Slip',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            if (subtitle != null && subtitle!.isNotEmpty)
              Text(
                subtitle!,
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
          ],
        ),
        actions: [
          if (rawOcrText != null && rawOcrText!.trim().isNotEmpty)
            IconButton(
              icon: const Icon(Icons.text_snippet_outlined),
              tooltip: 'OCR Text',
              onPressed: () {
                showModalBottomSheet(
                  context: context,
                  builder: (_) => Padding(
                    padding: const EdgeInsets.all(20),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'OCR / QR Raw Output',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 12),
                          SelectableText(
                            rawOcrText!,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
      body: Center(
        child: exists
            ? InteractiveViewer(
                minScale: 0.8,
                maxScale: 4.5,
                child: Image.file(file, fit: BoxFit.contain),
              )
            : const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.receipt_long_rounded,
                      size: 64, color: Colors.white38),
                  SizedBox(height: 12),
                  Text(
                    'ไม่มีไฟล์รูปสลิป (Demo / No Image)',
                    style: TextStyle(color: Colors.white70),
                  ),
                ],
              ),
      ),
    );
  }
}
