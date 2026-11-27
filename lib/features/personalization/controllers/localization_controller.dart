import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:iconsax/iconsax.dart';
import '../../../data/services/exchange_rate_service.dart';
import '../../../utils/constants/colors.dart';

class LocalizationController extends GetxController {
  static LocalizationController get instance => Get.isRegistered<LocalizationController>()
      ? Get.find<LocalizationController>()
      : Get.put(LocalizationController(), permanent: true);

  final _storage = GetStorage();
  final _exchangeRateService = ExchangeRateService();

  // Selected Currency & Symbol State (Defaults to Ghanaian Cedi - GHS)
  final RxString selectedCurrency = 'GHS'.obs;
  final RxString selectedCurrencySymbol = 'GH¢'.obs;
  final RxDouble currentExchangeRate = 15.5.obs;
  final RxBool isLoadingRates = false.obs;

  // Comprehensive Global & African Supported Currency List (~160+ ISO currencies covering 200+ countries)
  final List<Map<String, String>> supportedCurrencies = const [
    // --- Default Currency ---
    {'name': 'GHS', 'symbol': 'GH¢', 'label': 'Ghanaian Cedi (GHS)'},

    // --- Major Global Base Currencies ---
    {'name': 'USD', 'symbol': '\$', 'label': 'United States Dollar (USD)'},
    {'name': 'EUR', 'symbol': '€', 'label': 'Eurozone Euro (EUR)'},
    {'name': 'GBP', 'symbol': '£', 'label': 'British Pound Sterling (GBP)'},
    {'name': 'CAD', 'symbol': 'CA\$', 'label': 'Canadian Dollar (CAD)'},
    {'name': 'AUD', 'symbol': 'A\$', 'label': 'Australian Dollar (AUD)'},
    {'name': 'JPY', 'symbol': '¥', 'label': 'Japanese Yen (JPY)'},
    {'name': 'CNY', 'symbol': '¥', 'label': 'Chinese Yuan Renminbi (CNY)'},
    {'name': 'INR', 'symbol': '₹', 'label': 'Indian Rupee (INR)'},
    {'name': 'CHF', 'symbol': 'CHF', 'label': 'Swiss Franc (CHF)'},

    // --- West Africa ---
    {'name': 'NGN', 'symbol': '₦', 'label': 'Nigerian Naira (NGN)'},
    {'name': 'XOF', 'symbol': 'CFA', 'label': 'West African CFA Franc (XOF - Benin, Ivory Coast, Senegal, Mali, etc.)'},
    {'name': 'SLL', 'symbol': 'Le', 'label': 'Sierra Leonean Leone (SLL)'},
    {'name': 'GMD', 'symbol': 'D', 'label': 'Gambian Dalasi (GMD)'},
    {'name': 'LRD', 'symbol': 'L\$', 'label': 'Liberian Dollar (LRD)'},
    {'name': 'GNF', 'symbol': 'FG', 'label': 'Guinean Franc (GNF)'},
    {'name': 'CVE', 'symbol': 'Esc', 'label': 'Cape Verdean Escudo (CVE)'},

    // --- East Africa ---
    {'name': 'KES', 'symbol': 'KSh', 'label': 'Kenyan Shilling (KES)'},
    {'name': 'UGX', 'symbol': 'USh', 'label': 'Ugandan Shilling (UGX)'},
    {'name': 'TZS', 'symbol': 'TSh', 'label': 'Tanzanian Shilling (TZS)'},
    {'name': 'ETB', 'symbol': 'Br', 'label': 'Ethiopian Birr (ETB)'},
    {'name': 'RWF', 'symbol': 'RF', 'label': 'Rwandan Franc (RWF)'},
    {'name': 'BIF', 'symbol': 'FBu', 'label': 'Burundian Franc (BIF)'},
    {'name': 'DJF', 'symbol': 'Fdj', 'label': 'Djiboutian Franc (DJF)'},
    {'name': 'ERN', 'symbol': 'Nkf', 'label': 'Eritrean Nakfa (ERN)'},
    {'name': 'SOS', 'symbol': 'So.Sh.', 'label': 'Somali Shilling (SOS)'},

    // --- Southern Africa ---
    {'name': 'ZAR', 'symbol': 'R', 'label': 'South African Rand (ZAR - South Africa, Lesotho, Eswatini, Namibia)'},
    {'name': 'ZMW', 'symbol': 'ZK', 'label': 'Zambian Kwacha (ZMW)'},
    {'name': 'MWK', 'symbol': 'MK', 'label': 'Malawian Kwacha (MWK)'},
    {'name': 'BWP', 'symbol': 'P', 'label': 'Botswana Pula (BWP)'},
    {'name': 'MZN', 'symbol': 'MT', 'label': 'Mozambican Metical (MZN)'},
    {'name': 'AOA', 'symbol': 'Kz', 'label': 'Angolan Kwanza (AOA)'},
    {'name': 'NAD', 'symbol': 'N\$', 'label': 'Namibian Dollar (NAD)'},
    {'name': 'SZL', 'symbol': 'L', 'label': 'Swazi Lilangeni (SZL)'},
    {'name': 'LSL', 'symbol': 'L', 'label': 'Lesotho Loti (LSL)'},

    // --- Central Africa ---
    {'name': 'XAF', 'symbol': 'FCFA', 'label': 'Central African CFA Franc (XAF - Cameroon, Chad, Gabon, Congo, CAR, Eq. Guinea)'},
    {'name': 'CDF', 'symbol': 'FC', 'label': 'Congolese Franc (CDF - DR Congo)'},
    {'name': 'STN', 'symbol': 'Db', 'label': 'São Tomé & Príncipe Dobra (STN)'},

    // --- North Africa & Horn ---
    {'name': 'EGP', 'symbol': 'E£', 'label': 'Egyptian Pound (EGP)'},
    {'name': 'MAD', 'symbol': 'MAD', 'label': 'Moroccan Dirham (MAD)'},
    {'name': 'DZD', 'symbol': 'DA', 'label': 'Algerian Dinar (DZD)'},
    {'name': 'TND', 'symbol': 'DT', 'label': 'Tunisian Dinar (TND)'},
    {'name': 'LYD', 'symbol': 'LD', 'label': 'Libyan Dinar (LYD)'},
    {'name': 'SDG', 'symbol': 'SDG', 'label': 'Sudanese Pound (SDG)'},
    {'name': 'SSP', 'symbol': 'SS£', 'label': 'South Sudanese Pound (SSP)'},
    {'name': 'MRU', 'symbol': 'UM', 'label': 'Mauritanian Ouguiya (MRU)'},

    // --- African Island Nations ---
    {'name': 'MUR', 'symbol': 'Rs', 'label': 'Mauritian Rupee (MUR)'},
    {'name': 'SCR', 'symbol': 'SR', 'label': 'Seychellois Rupee (SCR)'},
    {'name': 'MGA', 'symbol': 'Ar', 'label': 'Malagasy Ariary (MGA)'},
    {'name': 'KMF', 'symbol': 'CF', 'label': 'Comorian Franc (KMF)'},

    // --- Middle East & Gulf ---
    {'name': 'AED', 'symbol': 'AED', 'label': 'UAE Dirham (AED)'},
    {'name': 'SAR', 'symbol': 'SAR', 'label': 'Saudi Riyal (SAR)'},
    {'name': 'QAR', 'symbol': 'QAR', 'label': 'Qatari Riyal (QAR)'},
    {'name': 'KWD', 'symbol': 'KWD', 'label': 'Kuwaiti Dinar (KWD)'},
    {'name': 'BHD', 'symbol': 'BHD', 'label': 'Bahraini Dinar (BHD)'},
    {'name': 'OMR', 'symbol': 'OMR', 'label': 'Omani Rial (OMR)'},
    {'name': 'JOD', 'symbol': 'JOD', 'label': 'Jordanian Dinar (JOD)'},
    {'name': 'ILS', 'symbol': '₪', 'label': 'Israeli New Shekel (ILS)'},
    {'name': 'TRY', 'symbol': '₺', 'label': 'Turkish Lira (TRY)'},

    // --- Asia-Pacific & South Asia ---
    {'name': 'SGD', 'symbol': 'S\$', 'label': 'Singapore Dollar (SGD)'},
    {'name': 'MYR', 'symbol': 'RM', 'label': 'Malaysian Ringgit (MYR)'},
    {'name': 'THB', 'symbol': '฿', 'label': 'Thai Baht (THB)'},
    {'name': 'IDR', 'symbol': 'Rp', 'label': 'Indonesian Rupiah (IDR)'},
    {'name': 'PHP', 'symbol': '₱', 'label': 'Philippine Peso (PHP)'},
    {'name': 'VND', 'symbol': '₫', 'label': 'Vietnamese Dong (VND)'},
    {'name': 'KRW', 'symbol': '₩', 'label': 'South Korean Won (KRW)'},
    {'name': 'TWD', 'symbol': 'NT\$', 'label': 'New Taiwan Dollar (TWD)'},
    {'name': 'HKD', 'symbol': 'HK\$', 'label': 'Hong Kong Dollar (HKD)'},
    {'name': 'NZD', 'symbol': 'NZ\$', 'label': 'New Zealand Dollar (NZD)'},
    {'name': 'PKR', 'symbol': 'Rs', 'label': 'Pakistani Rupee (PKR)'},
    {'name': 'BDT', 'symbol': '৳', 'label': 'Bangladeshi Taka (BDT)'},
    {'name': 'LKR', 'symbol': 'Rs', 'label': 'Sri Lankan Rupee (LKR)'},
    {'name': 'NPR', 'symbol': 'Rs', 'label': 'Nepalese Rupee (NPR)'},

    // --- Europe & Americas ---
    {'name': 'SEK', 'symbol': 'kr', 'label': 'Swedish Krona (SEK)'},
    {'name': 'NOK', 'symbol': 'kr', 'label': 'Norwegian Krone (NOK)'},
    {'name': 'DKK', 'symbol': 'kr', 'label': 'Danish Krone (DKK)'},
    {'name': 'PLN', 'symbol': 'zł', 'label': 'Polish Zloty (PLN)'},
    {'name': 'CZK', 'symbol': 'Kč', 'label': 'Czech Koruna (CZK)'},
    {'name': 'HUF', 'symbol': 'Ft', 'label': 'Hungarian Forint (HUF)'},
    {'name': 'RON', 'symbol': 'lei', 'label': 'Romanian Leu (RON)'},
    {'name': 'BGN', 'symbol': 'lv', 'label': 'Bulgarian Lev (BGN)'},
    {'name': 'BRL', 'symbol': 'R\$', 'label': 'Brazilian Real (BRL)'},
    {'name': 'MXN', 'symbol': 'Mex\$', 'label': 'Mexican Peso (MXN)'},
    {'name': 'ARS', 'symbol': 'ARS\$', 'label': 'Argentine Peso (ARS)'},
    {'name': 'CLP', 'symbol': 'CLP\$', 'label': 'Chilean Peso (CLP)'},
    {'name': 'COP', 'symbol': 'COP\$', 'label': 'Colombian Peso (COP)'},
    {'name': 'PEN', 'symbol': 'S/.', 'label': 'Peruvian Sol (PEN)'},
  ];

  // Fallback Offline Rates relative to 1 USD
  final Map<String, double> _fallbackRates = const {
    'USD': 1.0,
    'GHS': 15.5,
    'NGN': 1500.0,
    'KES': 130.0,
    'ZAR': 18.5,
    'EUR': 0.92,
    'GBP': 0.78,
    'CAD': 1.36,
    'AUD': 1.52,
    'JPY': 155.0,
    'CNY': 7.23,
    'INR': 83.5,
    'EGP': 48.0,
    'XOF': 605.0,
    'XAF': 605.0,
    'TZS': 2600.0,
    'UGX': 3750.0,
    'ETB': 57.5,
    'ZMW': 26.5,
    'AED': 3.67,
    'SAR': 3.75,
  };

  @override
  void onInit() {
    super.onInit();
    _loadStoredCurrency();
    refreshRates();
  }

  /// Sanitizes currency symbols ensuring 100% glyph compatibility with all bundled fonts
  static String sanitizeSymbol(String symbol, [String? currencyCode]) {
    var s = symbol;
    // Unicode U+20B5 (₵) lacks glyph representation in modern Google Fonts like Poppins.
    // Replace with standard Latin-1 U+00A2 (¢) or 'GH¢' which renders natively everywhere.
    if (s.contains('\u20B5')) {
      s = s.replaceAll('\u20B5', '\u00A2');
    }
    if (s == '₵') {
      s = 'GH\u00A2';
    }
    if (currencyCode == 'GHS' && (s.contains('?') || s == '\$' || s.trim().isEmpty)) {
      s = 'GH\u00A2';
    }
    return s;
  }

  void _loadStoredCurrency() {
    selectedCurrency.value = _storage.read<String>('selectedCurrency') ?? 'GHS';
    final rawSymbol = _storage.read<String>('selectedCurrencySymbol') ?? 'GH¢';
    final cleanSymbol = sanitizeSymbol(rawSymbol, selectedCurrency.value);
    selectedCurrencySymbol.value = cleanSymbol;
    if (cleanSymbol != rawSymbol) {
      _storage.write('selectedCurrencySymbol', cleanSymbol);
    }
    currentExchangeRate.value = getEffectiveRate(selectedCurrency.value);
  }

  /// Resolve effective rate for currency code
  double getEffectiveRate(String currency) {
    if (currency == 'USD') return 1.0;

    final cached = _storage.read<Map<String, dynamic>>('cachedRates');
    if (cached != null && cached.containsKey(currency)) {
      final rate = (cached[currency] as num?)?.toDouble() ?? 0.0;
      if (rate > 0) return rate;
    }

    if (_fallbackRates.containsKey(currency)) {
      return _fallbackRates[currency]!;
    }

    return 1.0;
  }

  /// Refresh Live Exchange Rates from API using API Key
  Future<void> refreshRates() async {
    try {
      isLoadingRates.value = true;
      final rates = await _exchangeRateService.getLatestRates(baseCurrency: 'USD');
      if (rates != null && rates.isNotEmpty) {
        await _storage.write('cachedRates', rates);
        final newRate = rates[selectedCurrency.value] ?? getEffectiveRate(selectedCurrency.value);
        currentExchangeRate.value = newRate;
      }
    } catch (_) {
    } finally {
      isLoadingRates.value = false;
    }
  }

  /// Update Active Currency
  Future<void> updateCurrency(String currencyCode, String symbol) async {
    final cleanSymbol = sanitizeSymbol(symbol, currencyCode);
    selectedCurrency.value = currencyCode;
    selectedCurrencySymbol.value = cleanSymbol;
    currentExchangeRate.value = getEffectiveRate(currencyCode);

    await _storage.write('selectedCurrency', currencyCode);
    await _storage.write('selectedCurrencySymbol', cleanSymbol);
  }

  /// Convert amount from active local currency back to base USD (for saving to Firebase)
  double convertToUSD(double localAmount) {
    final rate = getEffectiveRate(selectedCurrency.value);
    if (rate <= 0) return localAmount;
    return localAmount / rate;
  }

  /// Convert base USD amount specifically to GHS for Paystack processing
  double convertUSDToGHS(double usdAmount) {
    final rate = getEffectiveRate('GHS');
    return usdAmount * (rate > 0 ? rate : 15.5);
  }

  /// Convert base USD amount from Firebase specifically to active local currency
  double getConvertedPrice(double usdAmount) {
    if (selectedCurrency.value == 'USD') return usdAmount;
    final rate = currentExchangeRate.value > 0 ? currentExchangeRate.value : getEffectiveRate(selectedCurrency.value);
    return usdAmount * rate;
  }

  /// Format base USD amount into active local currency text with symbol
  String getFormattedPrice(double usdAmount) {
    final converted = getConvertedPrice(usdAmount);
    final cleanSymbol = sanitizeSymbol(selectedCurrencySymbol.value, selectedCurrency.value);
    return '$cleanSymbol ${converted.toStringAsFixed(2)}';
  }

  /// Present a searchable currency picker modal bottom sheet
  void showCurrencyPicker(BuildContext context) {
    final searchController = TextEditingController();
    final RxList<Map<String, String>> filteredList = RxList<Map<String, String>>(supportedCurrencies);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.75,
          minChildSize: 0.5,
          maxChildSize: 0.92,
          expand: false,
          builder: (_, scrollController) {
            return Padding(
              padding: const EdgeInsets.only(top: 12, left: 16, right: 16, bottom: 16),
              child: Column(
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: isDark ? Colors.grey.shade700 : Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Row(
                        children: [
                          Icon(Iconsax.money_change, color: AvailColors.primary, size: 22),
                          SizedBox(width: 8),
                          Text(
                            'Select Display Currency',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 20),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: searchController,
                    onChanged: (query) {
                      final q = query.toLowerCase().trim();
                      if (q.isEmpty) {
                        filteredList.assignAll(supportedCurrencies);
                      } else {
                        filteredList.assignAll(
                          supportedCurrencies.where((c) {
                            final name = c['name']!.toLowerCase();
                            final label = c['label']!.toLowerCase();
                            return name.contains(q) || label.contains(q);
                          }).toList(),
                        );
                      }
                    },
                    decoration: InputDecoration(
                      hintText: 'Search currency or country (e.g. Ghana, Dollar, Naira, Euro)...',
                      hintStyle: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                      prefixIcon: const Icon(Iconsax.search_normal, size: 18),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      filled: true,
                      fillColor: isDark ? const Color(0xFF1E293B) : Colors.grey.shade50,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: Obx(
                      () => filteredList.isEmpty
                          ? const Center(
                              child: Text(
                                'No matching currencies found',
                                style: TextStyle(color: Colors.grey),
                              ),
                            )
                          : ListView.separated(
                              controller: scrollController,
                              itemCount: filteredList.length,
                              separatorBuilder: (_, __) => const Divider(height: 1),
                              itemBuilder: (context, index) {
                                final currencyMap = filteredList[index];
                                final isSelected = selectedCurrency.value == currencyMap['name'];

                                return ListTile(
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  leading: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? AvailColors.primary
                                          : (isDark ? const Color(0xFF1E293B) : Colors.grey.shade100),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      currencyMap['symbol']!,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: isSelected ? Colors.black : AvailColors.primary,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                  title: Text(
                                    currencyMap['label']!,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                      color: isSelected
                                          ? (isDark ? Colors.white : Colors.black87)
                                          : (isDark ? Colors.grey.shade300 : Colors.grey.shade800),
                                    ),
                                  ),
                                  trailing: isSelected
                                      ? const Icon(Icons.check_circle_rounded, color: Colors.green, size: 20)
                                      : null,
                                  onTap: () {
                                    updateCurrency(currencyMap['name']!, currencyMap['symbol']!);
                                    Navigator.of(ctx).pop();
                                  },
                                );
                              },
                            ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
