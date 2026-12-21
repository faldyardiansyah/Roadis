import 'dart:async';
import 'dart:typed_data';

import 'package:get/get.dart';
import 'package:roadis/utils/widgets/show_snackbar.dart';
import 'package:awesome_snackbar_content/awesome_snackbar_content.dart';

import '../models/chat_message_model.dart';
import '../services/chat_service.dart';

class ChatController extends GetxController {
  final int laporanId;
  final ChatService _service = ChatService();

  ChatController({required this.laporanId});

  final RxList<ChatMessageModel> messages = <ChatMessageModel>[].obs;

  final RxBool isLoading = true.obs;
  final RxBool isSending = false.obs;
  final RxString errorMessage = ''.obs;

  Timer? _timer;
  bool _requestBerjalan = false;

  @override
  void onInit() {
    super.onInit();

    muatChat();

    // Memeriksa balasan admin secara berkala agar terasa realtime.
    _timer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => muatChat(silent: true),
    );
  }

  Future<void> muatChat({bool silent = false}) async {
    if (_requestBerjalan) return;

    _requestBerjalan = true;

    if (!silent) {
      isLoading.value = true;
      errorMessage.value = '';
    }

    try {
      final hasil = await _service.getChatWarga(laporanId);

      messages.assignAll(hasil);
      errorMessage.value = '';
    } catch (e) {
      if (!silent) {
        errorMessage.value = e.toString();
      }
    } finally {
      _requestBerjalan = false;
      isLoading.value = false;
    }
  }

  Future<Uint8List> getCitizenAttachment(int chatId) =>
      _service.getCitizenAttachment(chatId);

  Future<bool> kirimPesan(String teks, {Uint8List? image}) async {
    final pesan = teks.trim();

    if ((pesan.isEmpty && image == null) || isSending.value) {
      return false;
    }

    isSending.value = true;

    try {
      await _service.kirimPesanWarga(
        laporanId: laporanId,
        pesan: pesan,
        image: image,
      );

      await muatChat(silent: true);
      return true;
    } catch (e) {
      showAwesomeSnackbar(
        title: 'Gagal',
        message: e is ChatException ? e.message : 'Pesan gagal dikirim',
        contentType: ContentType.failure,
      );

      return false;
    } finally {
      isSending.value = false;
    }
  }

  @override
  void onClose() {
    _timer?.cancel();
    super.onClose();
  }
}
