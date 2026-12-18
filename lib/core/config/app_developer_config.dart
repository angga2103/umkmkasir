class DonationWallet {
  const DonationWallet({
    required this.name,
    required this.number,
    required this.subtitle,
  });

  final String name;
  final String number;
  final String subtitle;
}

class AppDeveloperConfig {
  AppDeveloperConfig._();

  static const String appName = 'Kasir UMKM Cepat';
  static const String appVersion = '1.2.0';
  static const String developerNames = 'Mas Angga / Mas Ansor';
  static const String developerRole = 'Developer Aplikasi Kasir UMKM Cepat.';
  static const String whatsappDisplay = '081775700114';
  static const String whatsappE164 = '6281775700114';
  static const String supportIntro =
      'Jika aplikasi Kasir UMKM Cepat bermanfaat dan membantu aktivitas usaha Anda, '
      'kami mengajak Anda untuk ikut mendukung pengembangan aplikasi ini melalui donasi sukarela.\n\n'
      'Dukungan Anda sangat berarti untuk membantu kami terus melakukan perbaikan, '
      'menghadirkan fitur-fitur baru, meningkatkan keamanan, dan menjaga aplikasi ini agar semakin baik.\n\n'
      'Tidak ada kewajiban untuk berdonasi. Menggunakan aplikasi, memberikan masukan, '
      'dan membagikannya kepada sesama pelaku UMKM juga merupakan dukungan yang sangat berharga bagi kami.\n\n'
      'Terima kasih telah menjadi bagian dari perjalanan pengembangan Kasir UMKM Cepat.';

  static const List<DonationWallet> donationWallets = [
    DonationWallet(
      name: 'DANA',
      number: whatsappDisplay,
      subtitle: 'Transfer saldo DANA ke nomor developer',
    ),
    DonationWallet(
      name: 'GoPay',
      number: whatsappDisplay,
      subtitle: 'Transfer saldo GoPay ke nomor developer',
    ),
    DonationWallet(
      name: 'ShopeePay',
      number: whatsappDisplay,
      subtitle: 'Transfer saldo ShopeePay ke nomor developer',
    ),
  ];
}
