import 'dart:io';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:iconsax/iconsax.dart';
import 'package:path_provider/path_provider.dart';
import '../../../../utils/constants/colors.dart';
import '../../controllers/localization_controller.dart';

class DataOfflineSettingsScreen extends StatefulWidget {
  const DataOfflineSettingsScreen({super.key});

  @override
  State<DataOfflineSettingsScreen> createState() =>
      _DataOfflineSettingsScreenState();
}

class _DataOfflineSettingsScreenState extends State<DataOfflineSettingsScreen> {
  final _storage = GetStorage();
  bool _isCalculating = true;
  bool _isClearing = false;
  double _cacheSizeMb = 0.0;
  int _cachedJobsCount = 0;

  @override
  void initState() {
    super.initState();
    _inspectStorage();
  }

  Future<void> _inspectStorage() async {
    setState(() => _isCalculating = true);
    int totalBytes = 0;

    try {
      totalBytes += PaintingBinding.instance.imageCache.currentSizeBytes;
      final tempDir = await getTemporaryDirectory();
      if (await tempDir.exists()) {
        await for (final entity in tempDir.list(recursive: true, followLinks: false)) {
          if (entity is File) {
            try {
              totalBytes += await entity.length();
            } catch (_) {}
          }
        }
      }
    } catch (_) {}

    final cachedJobs = _storage.read<List<dynamic>>('cached_active_jobs_v1');

    if (mounted) {
      setState(() {
        _cacheSizeMb = totalBytes / (1024 * 1024);
        _cachedJobsCount = cachedJobs?.length ?? 0;
        _isCalculating = false;
      });
    }
  }

  Future<void> _clearTempCache() async {
    setState(() => _isClearing = true);
    try {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();

      final tempDir = await getTemporaryDirectory();
      if (await tempDir.exists()) {
        await for (final entity in tempDir.list(recursive: false, followLinks: false)) {
          try {
            await entity.delete(recursive: true);
          } catch (_) {}
        }
      }

      await _inspectStorage();
      Get.snackbar(
        'Cache Cleared',
        'Temporary media & route cache cleared. Active job cache and login session were preserved.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.black87,
        colorText: Colors.white,
      );
    } catch (e) {
      Get.snackbar('Cache Notice', 'Could not clear some temporary files: $e', snackPosition: SnackPosition.BOTTOM);
    } finally {
      if (mounted) setState(() => _isClearing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final loc = LocalizationController.instance;
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: dark ? const Color(0xFF0A101D) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text(
          'Offline Corridors & Data',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 18,
            color: dark ? Colors.white : Colors.black87,
          ),
        ),
        backgroundColor: dark ? const Color(0xFF0F172A) : Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: Icon(Iconsax.arrow_left, color: dark ? Colors.white : Colors.black87),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 1. Offline Freight Resilience Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: AvailColors.navyGradient,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Iconsax.wifi_square, color: AvailColors.primary, size: 22),
                    SizedBox(width: 10),
                    Text(
                      'Highway Dead-Zone Resilience',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  'Haujzo Pro automatically caches active trip details, waypoint corridors, and fallback exchange rates locally so you can continue viewing job manifests and offline route paths when cellular signal drops on rural highways.',
                  style: TextStyle(color: Colors.white70, fontSize: 12, height: 1.45),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Cached Active Jobs Ready Offline',
                        style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.greenAccent.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '$_cachedJobsCount Trip(s)',
                          style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold, fontSize: 11.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          _sectionHeader('EXCHANGE RATES & PRICING SYNC', dark),
          Container(
            decoration: _cardDecoration(dark),
            child: Obx(() {
              return Column(
                children: [
                  ListTile(
                    leading: _iconBadge(Iconsax.money_change, AvailColors.primary),
                    title: Text(
                      'Active Currency: ${loc.selectedCurrency.value} (${loc.selectedCurrencySymbol.value})',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                    ),
                    subtitle: Text(
                      '1 USD = ${loc.currentExchangeRate.value.toStringAsFixed(2)} ${loc.selectedCurrency.value} • Paystack settlements execute in GHS',
                      style: TextStyle(fontSize: 11.5, color: dark ? Colors.grey.shade400 : Colors.grey.shade600),
                    ),
                    trailing: loc.isLoadingRates.value
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: AvailColors.primary),
                          )
                        : TextButton(
                            onPressed: () async {
                              await loc.refreshRates();
                              Get.snackbar(
                                'Rates Updated',
                                'Live currency conversion rates refreshed.',
                                snackPosition: SnackPosition.BOTTOM,
                              );
                            },
                            child: const Text('Sync Now', style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                  ),
                ],
              );
            }),
          ),

          const SizedBox(height: 20),

          _sectionHeader('LOCAL STORAGE & CACHE', dark),
          Container(
            decoration: _cardDecoration(dark),
            child: Column(
              children: [
                ListTile(
                  leading: _iconBadge(Iconsax.folder_open, Colors.cyan),
                  title: const Text(
                    'Temporary Media & Tile Cache',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                  ),
                  subtitle: Text(
                    _isCalculating
                        ? 'Calculating temporary storage...'
                        : 'Current temporary files & cached images: ${_cacheSizeMb.toStringAsFixed(2)} MB',
                    style: TextStyle(fontSize: 11.5, color: dark ? Colors.grey.shade400 : Colors.grey.shade600),
                  ),
                  trailing: IconButton(
                    icon: const Icon(Iconsax.refresh, size: 18, color: Colors.grey),
                    onPressed: _inspectStorage,
                  ),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _isClearing ? null : _clearTempCache,
                      icon: _isClearing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Iconsax.trash, size: 17, color: Colors.white),
                      label: Text(
                        _isClearing ? 'Clearing Cache...' : 'Clear Temporary Cache Safely',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.redAccent,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        elevation: 0,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _sectionHeader(String title, bool dark) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.8,
          color: dark ? Colors.grey.shade400 : Colors.grey.shade700,
        ),
      ),
    );
  }

  BoxDecoration _cardDecoration(bool dark) {
    return BoxDecoration(
      color: dark ? const Color(0xFF1E293B) : Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: dark ? const Color(0xFF334155) : Colors.grey.shade200),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: dark ? 0.15 : 0.02),
          blurRadius: 6,
          offset: const Offset(0, 2),
        ),
      ],
    );
  }

  Widget _iconBadge(IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, color: color, size: 20),
    );
  }
}
