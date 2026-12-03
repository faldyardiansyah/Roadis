import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/chat_service.dart';

class PrivateChatImage extends StatefulWidget {
  const PrivateChatImage({super.key, required this.load, this.sentAt});

  final Future<Uint8List> Function() load;
  final DateTime? sentAt;

  @override
  State<PrivateChatImage> createState() => _PrivateChatImageState();
}

class _PrivateChatImageState extends State<PrivateChatImage> {
  late Future<Uint8List> _image = widget.load();

  Widget _loadError(String message, {bool retry = true}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(message),
        if (retry)
          TextButton.icon(
            onPressed: () => setState(() => _image = widget.load()),
            icon: const Icon(Icons.refresh),
            label: const Text('Muat ulang gambar'),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        FutureBuilder<Uint8List>(
          future: _image,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              );
            }
            final bytes = snapshot.data;
            if (bytes == null) {
              final error = snapshot.error;
              final chatError = error is ChatException ? error : null;
              return _loadError(
                chatError?.message ?? 'Gambar chat tidak dapat dimuat.',
                retry: !const {401, 403, 404}.contains(chatError?.statusCode),
              );
            }
            return ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.memory(
                bytes,
                cacheWidth: 640,
                width: 190,
                height: 142,
                fit: BoxFit.contain,
                semanticLabel: 'Gambar chat',
                errorBuilder: (_, _, _) =>
                    _loadError('Gambar gagal ditampilkan.'),
              ),
            );
          },
        ),
        if (widget.sentAt case final time?)
          Text(
            TimeOfDay.fromDateTime(time).format(context),
            style: Theme.of(context).textTheme.labelSmall,
          ),
      ],
    );
  }
}
