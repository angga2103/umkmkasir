import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/app_developer_config.dart';
import '../../../core/utils/snackbar_helper.dart';

class TentangAplikasiScreen extends StatelessWidget {
  const TentangAplikasiScreen({super.key});

  Future<void> _copyText(
    BuildContext context,
    String text,
    String label,
  ) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) {
      SnackbarHelper.showSuccess(context, '$label disalin ($text)');
    }
  }

  Future<void> _openDeveloperWhatsApp(BuildContext context) async {
    final uri = Uri.parse(
      'https://wa.me/${AppDeveloperConfig.whatsappE164}'
      '?text=${Uri.encodeComponent('Halo Mas Angga / Mas Ansor, saya pengguna aplikasi Kasir UMKM Cepat.')}',
    );
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && context.mounted) {
        SnackbarHelper.showWarning(
          context,
          'WhatsApp tidak ditemukan. Silakan salin nomor ${AppDeveloperConfig.whatsappDisplay}.',
        );
      }
    } catch (_) {
      if (context.mounted) {
        SnackbarHelper.showWarning(
          context,
          'Tidak dapat membuka WhatsApp. Nomor telah tersedia untuk disalin.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isWide = MediaQuery.of(context).size.width >= 760;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tentang Aplikasi'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: isWide ? 820 : 680),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // 1-4. Developer Identity & WhatsApp
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Image.asset(
                              'assets/images/app_logo.png',
                              width: 56,
                              height: 56,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => CircleAvatar(
                                radius: 26,
                                backgroundColor: theme.colorScheme.primary
                                    .withValues(alpha: 0.14),
                                child: Icon(
                                  Icons.storefront_rounded,
                                  size: 28,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  AppDeveloperConfig.appName,
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  'Versi ${AppDeveloperConfig.appVersion} • Offline-First POS',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 24),
                      Text(
                        'Dikembangkan oleh',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        AppDeveloperConfig.developerNames,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        AppDeveloperConfig.developerRole,
                        style: theme.textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Butuh bantuan atau ingin memberikan masukan?\n'
                        'Hubungi developer melalui WhatsApp: ${AppDeveloperConfig.whatsappDisplay}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF16A34A),
                            ),
                            onPressed: () => _openDeveloperWhatsApp(context),
                            icon: const Icon(Icons.chat_outlined),
                            label: const Text('Hubungi Developer via WhatsApp'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _copyText(
                              context,
                              AppDeveloperConfig.whatsappDisplay,
                              'Nomor WhatsApp',
                            ),
                            icon: const Icon(Icons.copy_rounded, size: 18),
                            label: const Text('Salin Nomor WhatsApp'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 16),

              // 6-8. Donation & Support Section
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.favorite_rounded, color: Colors.red),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Dukung Pengembangan Aplikasi ❤️',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        AppDeveloperConfig.supportIntro,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (isWide)
                        Row(
                          children: AppDeveloperConfig.donationWallets
                              .map(
                                (w) => Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 4),
                                    child: _WalletCard(
                                      wallet: w,
                                      onCopy: () => _copyText(
                                        context,
                                        w.number,
                                        'Nomor ${w.name}',
                                      ),
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        )
                      else
                        Column(
                          children: AppDeveloperConfig.donationWallets
                              .map(
                                (w) => Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: _WalletCard(
                                    wallet: w,
                                    onCopy: () => _copyText(
                                      context,
                                      w.number,
                                      'Nomor ${w.name}',
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 20),
              Text(
                'Terima kasih telah mendukung karya pelaku teknologi untuk UMKM Indonesia.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}

class _WalletCard extends StatelessWidget {
  const _WalletCard({required this.wallet, required this.onCopy});

  final DonationWallet wallet;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final Color badgeColor;
    switch (wallet.name) {
      case 'DANA':
        badgeColor = const Color(0xFF118EEA);
      case 'GoPay':
        badgeColor = const Color(0xFF00AED6);
      default:
        badgeColor = const Color(0xFFEE4D2D);
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: badgeColor.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: badgeColor.withValues(alpha: 0.25)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 300;
          final badgeAndInfo = Row(
            children: [
              CircleAvatar(
                backgroundColor: badgeColor.withValues(alpha: 0.16),
                child: Icon(Icons.account_balance_wallet_outlined,
                    color: badgeColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      wallet.name,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: badgeColor,
                      ),
                    ),
                    Text(
                      wallet.number,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );

          final copyButton = OutlinedButton.icon(
            onPressed: onCopy,
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: const Text('Salin Nomor'),
          );

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                badgeAndInfo,
                const SizedBox(height: 10),
                copyButton,
              ],
            );
          }

          return Row(
            children: [
              Expanded(child: badgeAndInfo),
              const SizedBox(width: 8),
              copyButton,
            ],
          );
        },
      ),
    );
  }
}
