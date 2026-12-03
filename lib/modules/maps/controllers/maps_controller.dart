import 'package:get/get.dart';
import 'package:roadis/core/laporan/models/laporan_model.dart';
import 'package:roadis/core/laporan/models/map_marker_model.dart';
import 'package:roadis/core/laporan/services/laporan_service.dart';

class MapsController extends GetxController {
  final _service = LaporanService();

  final isLoading = true.obs;
  final errorMessage = RxnString();

  final semuaLaporan = <MapMarkerModel>[].obs;
  final selectedFilter = 'Semua'.obs;
  final selectedKewenangan = 'Semua'.obs;
  final selectedLaporan = Rxn<MapMarkerModel>();

  // menyimpan teks yang diketik di kotak pencarian
  final searchQuery = ''.obs;

  static const filterOptions = ['Semua', 'Diproses', 'Selesai'];
  static const kewenanganOptions = ['Semua', 'Desa', 'Kabupaten'];

  // Filter tampilan marker yang sudah dipublikasikan Backend.
  List<MapMarkerModel> get filteredLaporan {
    var result = semuaLaporan.toList();
    if (selectedFilter.value != 'Semua') {
      result = result
          .where((e) => e.status.statusLabel == selectedFilter.value)
          .toList();
    }

    if (selectedKewenangan.value != 'Semua') {
      final target = selectedKewenangan.value.toLowerCase();
      result = result.where((e) => e.jenisJalan == target).toList();
    }

    final query = searchQuery.value.trim().toLowerCase();
    if (query.isNotEmpty) {
      result = result.where((e) {
        return e.tipeKerusakan.toLowerCase().contains(query) ||
            (e.wilayahNama ?? '').toLowerCase().contains(query);
      }).toList();
    }

    return result;
  }

  int countFor(String filter) {
    if (filter == 'Semua') return semuaLaporan.length;
    return semuaLaporan.where((e) => e.status.statusLabel == filter).length;
  }

  @override
  void onInit() {
    super.onInit();
    fetchLaporan();
  }

  Future<void> fetchLaporan() async {
    isLoading.value = true;
    errorMessage.value = null;
    try {
      final data = await _service.getPeta();
      semuaLaporan.value = data;
      if (semuaLaporan.isNotEmpty) {
        selectedLaporan.value = semuaLaporan.first;
      } else {
        selectedLaporan.value = null;
      }
    } catch (e) {
      errorMessage.value = e.toString();
    } finally {
      isLoading.value = false;
    }
  }

  void selectFilter(String filter) {
    selectedFilter.value = filter;
  }

  void selectKewenangan(String kewenangan) {
    selectedKewenangan.value = kewenangan;
  }

  void selectLaporan(MapMarkerModel laporan) {
    selectedLaporan.value = laporan;
  }

  void closeDetailCard() {
    selectedLaporan.value = null;
  }

  // dipanggil setiap kali user ngetik
  void updateSearch(String query) {
    searchQuery.value = query;
  }

  // dipanggil dari tombol tune, reset semuanya
  void resetFilters() {
    searchQuery.value = '';
    selectedFilter.value = 'Semua';
    selectedKewenangan.value = 'Semua';
  }
}