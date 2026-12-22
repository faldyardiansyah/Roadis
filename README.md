<div align="center">

# ROADIS

**Sistem Deteksi Kerusakan Jalan Berbasis YOLOv11 dan GIS dengan Klasifikasi Kewenangan Jalan untuk Optimasi Routing Pengaduan Infrastruktur di Kabupaten Indramayu**

*#LaporkanKerusakanJalan, Bangun Jalan yang Lebih Baik*

<img src="docs/poster.webp" alt="Poster ROADIS" width="420">

</div>

## Tentang Proyek

ROADIS adalah aplikasi mobile berbasis Flutter untuk warga Kabupaten Indramayu dalam melaporkan kerusakan jalan. Foto jalan dianalisis dengan AI, lokasinya ditandai pada peta, dan laporan diteruskan sesuai kewenangan jalan.

Repositori ini berisi **aplikasi mobile**. Aplikasi membutuhkan backend API ROADIS yang berjalan terpisah.

## Fitur Utama

- **Deteksi kerusakan jalan** langsung di perangkat menggunakan YOLO11s (TensorFlow Lite).
- **Analisis AI alternatif** melalui backend (Groq). Jika salah satu mesin gagal, aplikasi mencoba mesin lainnya.
- **Laporan berbasis lokasi** dengan foto, GPS, dan pengecekan data jalan.
- **Peta interaktif** untuk melihat sebaran laporan.
- **Riwayat dan detail laporan** untuk memantau penanganan.
- **Chat** dengan lampiran gambar, serta notifikasi lokal.
- **Akun warga** dengan registrasi, login, login Google, dan pengelolaan profil.

## Kelas Kerusakan

| Kelas model | Nama di aplikasi |
|---|---|
| alligator cracking | Retak Buaya |
| edge cracking | Retak Tepi |
| longitudinal cracking | Retak Memanjang |
| transverse cracking | Retak Melintang |
| pothole | Lubang Jalan |
| rutting | Jalan Bergelombang |
| patching | Tambalan |

Parameter deteksi: input 800×800, confidence threshold 0,45, IoU threshold 0,45. Foto yang terlalu gelap ditolak oleh deteksi lokal.

## Teknologi

<div align="center">

**📱 Mobile**

![Flutter](https://img.shields.io/badge/Flutter-02569B?style=for-the-badge&logo=flutter&logoColor=white) ![Dart](https://img.shields.io/badge/Dart-0175C2?style=for-the-badge&logo=dart&logoColor=white) ![GetX](https://img.shields.io/badge/GetX-8A2BE2?style=for-the-badge)

**🗺️ GIS & Lokasi**

![flutter map](https://img.shields.io/badge/flutter_map-199900?style=for-the-badge&logo=leaflet&logoColor=white) ![OpenStreetMap](https://img.shields.io/badge/OpenStreetMap-7EBC6F?style=for-the-badge&logo=openstreetmap&logoColor=white) ![Geolocator](https://img.shields.io/badge/Geolocator-EA4335?style=for-the-badge&logo=googlemaps&logoColor=white)

**🤖 Kecerdasan Buatan**

![YOLO11s](https://img.shields.io/badge/YOLO11s-111F68?style=for-the-badge) ![TensorFlow Lite](https://img.shields.io/badge/TensorFlow_Lite-FF6F00?style=for-the-badge&logo=tensorflow&logoColor=white) ![Groq](https://img.shields.io/badge/Groq-F55036?style=for-the-badge)

**🔐 Layanan & DevOps**

![Google OAuth](https://img.shields.io/badge/Google_OAuth-4285F4?style=for-the-badge&logo=google&logoColor=white) ![GitHub Actions](https://img.shields.io/badge/GitHub_Actions-2088FF?style=for-the-badge&logo=githubactions&logoColor=white) ![Telegram](https://img.shields.io/badge/Telegram-26A5E4?style=for-the-badge&logo=telegram&logoColor=white)

</div>

## Alur Sistem

```mermaid
flowchart LR
    A[📸 Foto jalan] --> B{🤖 Analisis AI}
    B --> C[YOLO11s di perangkat]
    B --> D[Groq via backend]
    C --> E[📍 Lokasi GPS dan cek jalan]
    D --> E
    E --> F[🏛️ Klasifikasi kewenangan]
    F --> G[📨 Laporan diteruskan]
    G --> H[🗺️ Pantau di peta dan riwayat]
```

## Struktur Folder

```
lib/
├── auth/       # Login, registrasi, lupa password, sesi
├── core/       # Konfigurasi API, deteksi AI, data laporan
├── modules/    # home, camera, maps, history, chat, notification, profile
├── routes/     # Rute aplikasi
├── splash/     # Splash screen dan onboarding
└── utils/      # Warna, lokasi, widget umum
assets/
├── images/     # Gambar dan logo
├── lotties/    # Animasi
└── models/     # best.tflite
```

## Cara Menjalankan

### Prasyarat

- Flutter 3.47.9 (versi yang dipakai di CI)
- Android Studio / Android SDK (JDK 17)
- Perangkat Android atau emulator
- Backend API ROADIS yang aktif

### Instalasi

```bash
git clone https://github.com/faldyardiansyah/Roadis.git
cd Roadis
flutter pub get
flutter run --dart-define=API_BASE_URL=http://ALAMAT_BACKEND:8080/api
```

Ganti `ALAMAT_BACKEND` dengan IP atau domain backend. Untuk login Google, buat OAuth Client ID di Google Cloud Console dan daftarkan package name serta SHA-1 keystore Anda.

### Build APK Release

```bash
flutter build apk --release --dart-define=API_BASE_URL=https://domain-anda/api
```

Build release **wajib** memakai HTTPS.

### Menjalankan Test

```bash
flutter test
```

## Unduh Aplikasi

APK tersedia di halaman [Releases](https://github.com/faldyardiansyah/Roadis/releases).

## Tim Pengembang (Kelompok 8)

- Faldy Ardiansyah
- Hanif Kholilulloh
- Mutiara Indah Gunawan