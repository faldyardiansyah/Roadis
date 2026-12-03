import 'package:flutter_test/flutter_test.dart';
import 'package:roadis/core/laporan/models/map_marker_model.dart';
import 'package:roadis/modules/chat/models/chat_message_model.dart';

void main() {
  test('map reads marker fields and ignores nonpublic statuses', () {
    final marker = {
      'id': 10,
      'latitude': -6.35,
      'longitude': 108.32,
      'tipe_kerusakan': 'Retak',
      'jenis_jalan': 'kabupaten',
      'wilayah_nama': 'Wilayah uji',
      'severity': null,
    };
    final markers = MapMarkerModel.parseList([
      {...marker, 'status': 'proses'},
      {...marker, 'id': 11, 'status': 'selesai'},
      {...marker, 'id': 12, 'status': 'menunggu'},
      {...marker, 'id': 13, 'status': 'ditolak'},
    ]);
    expect(markers.map((point) => point.id), [10, 11]);
    expect(markers.first.latitude, -6.35);
    expect(markers.first.tipeKerusakan, 'Retak');
    expect(markers.first.jenisJalan, 'kabupaten');
  });

  test('parses admin timeline events without generating citizen text', () {
    final older = ChatMessageModel.fromTimeline({
      'chat_id': 9,
      'laporan_id': 41,
      'sender_type': 'admin',
      'sender_id': 4,
      'recipient_id': 7,
      'text': 'Balasan awal',
      'sent_at': '2026-12-03T10:00:00.000001Z',
      'attachment': {'url': 'https://example.invalid/old.png', 'nama': 'old.png'},
    });
    final newer = ChatMessageModel.fromTimeline({
      'chat_id': 9,
      'laporan_id': 41,
      'sender_type': 'admin',
      'sender_id': 4,
      'recipient_id': 7,
      'text': 'Balasan baru',
      'sent_at': '2026-12-03T10:00:00.000002Z',
    });
    expect([older.balasan, newer.balasan], ['Balasan awal', 'Balasan baru']);
    expect(older.isAdminEvent, isTrue);
    expect(older.pesan, isEmpty);
    expect(older.adminId, 4);
    expect(older.userId, 7);
    expect(older.laporanId, 41);
    expect(older.lampiranBalasanNama, 'old.png');
    expect(older.sentAt!.isBefore(newer.sentAt!), isTrue);
  });
}
