# Kasir UMKM Cepat (Android APK Mobile-First)

Aplikasi Point-of-Sale (POS) offline-first berbasis Flutter + SQLite untuk UMKM Indonesia (Warung Kopi, Warung Madura, Warteg, Toko Kelontong), hasil migrasi dan perbaikan menyeluruh dari versi PWA Termux.

## Fitur Utama
- **Kasir Cepat + Barcode Scanner Kamera**: Cari produk, scan barcode via kamera (`mobile_scanner`), toggle harga grosir, diskon per item (Rp / %), metode Tunai / QRIS / Hutang, validasi stok real-time & cek limit hutang.
- **Cetak Struk Thermal Premium (58mm & 80mm)**: Bluetooth Classic SPP & BLE (`print_bluetooth_thermal` + `esc_pos_utils_plus`), dukungan logo toko, header & alamat toko, status `LUNAS` / `HUTANG`, QR Code transaksi (mode Native ESC/POS atau Raster Bitmap untuk printer ekonomis).
- **Produk & Kategori**: CRUD produk, stok minimum, barcode, harga beli/jual/grosir, serta sistem barang titipan/konsinyasi (`BAGI_HASIL` / `FIX_MARGIN`).
- **Pelanggan & Hutang**: Limit hutang, cicilan bertahap, riwayat pembayaran, deteksi jatuh tempo otomatis, dan kirim tagihan terperinci ke WhatsApp.
- **Konsinyasi**: Perhitungan bagi hasil supplier otomatis yang sudah memperhitungkan retur dan mencegah settlement ganda.
- **Laporan & Retur**: Ringkasan harian/bulanan akurat (timezone lokal WIB/WITA/WIT, snapshot HPP saat transaksi, laba bersih akurat pasca-retur), biaya operasional, export CSV & backup JSON lengkap (kompatibel restore dari backup PWA lama).

## Build APK Release
```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```
Output APK: `build/app/outputs/flutter-apk/app-release.apk`
