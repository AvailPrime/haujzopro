class AvailCountry {
  final String name;
  final String code; // ISO 3166-1 alpha-2
  final String phoneCode;
  final String flag;

  const AvailCountry({
    required this.name,
    required this.code,
    required this.phoneCode,
    required this.flag,
  });

  static const List<AvailCountry> africanCountries = [
    AvailCountry(name: 'Algeria', code: 'DZ', phoneCode: '+213', flag: '🇩🇿'),
    AvailCountry(name: 'Angola', code: 'AO', phoneCode: '+244', flag: '🇦🇴'),
    AvailCountry(name: 'Benin', code: 'BJ', phoneCode: '+229', flag: '🇧🇯'),
    AvailCountry(name: 'Botswana', code: 'BW', phoneCode: '+267', flag: '🇧🇼'),
    AvailCountry(name: 'Burkina Faso', code: 'BF', phoneCode: '+226', flag: '🇧🇫'),
    AvailCountry(name: 'Burundi', code: 'BI', phoneCode: '+257', flag: '🇧🇮'),
    AvailCountry(name: 'Cameroon', code: 'CM', phoneCode: '+237', flag: '🇨🇲'),
    AvailCountry(name: 'Chad', code: 'TD', phoneCode: '+235', flag: '🇹🇩'),
    AvailCountry(name: 'Congo', code: 'CG', phoneCode: '+242', flag: '🇨🇬'),
    AvailCountry(name: 'Egypt', code: 'EG', phoneCode: '+20', flag: '🇪🇬'),
    AvailCountry(name: 'Ethiopia', code: 'ET', phoneCode: '+251', flag: '🇪🇹'),
    AvailCountry(name: 'Gabon', code: 'GA', phoneCode: '+241', flag: '🇬🇦'),
    AvailCountry(name: 'Gambia', code: 'GM', phoneCode: '+220', flag: '🇬🇲'),
    AvailCountry(name: 'Ghana', code: 'GH', phoneCode: '+233', flag: '🇬🇭'),
    AvailCountry(name: 'Guinea', code: 'GN', phoneCode: '+224', flag: '🇬🇳'),
    AvailCountry(name: 'Ivory Coast', code: 'CI', phoneCode: '+225', flag: '🇨🇮'),
    AvailCountry(name: 'Kenya', code: 'KE', phoneCode: '+254', flag: '🇰🇪'),
    AvailCountry(name: 'Liberia', code: 'LR', phoneCode: '+231', flag: '🇱🇷'),
    AvailCountry(name: 'Mali', code: 'ML', phoneCode: '+223', flag: '🇲🇱'),
    AvailCountry(name: 'Morocco', code: 'MA', phoneCode: '+212', flag: '🇲🇦'),
    AvailCountry(name: 'Mozambique', code: 'MZ', phoneCode: '+258', flag: '🇲🇿'),
    AvailCountry(name: 'Namibia', code: 'NA', phoneCode: '+264', flag: '🇳🇦'),
    AvailCountry(name: 'Niger', code: 'NE', phoneCode: '+227', flag: '🇳🇪'),
    AvailCountry(name: 'Nigeria', code: 'NG', phoneCode: '+234', flag: '🇳🇬'),
    AvailCountry(name: 'Rwanda', code: 'RW', phoneCode: '+250', flag: '🇷🇼'),
    AvailCountry(name: 'Senegal', code: 'SN', phoneCode: '+221', flag: '🇸🇳'),
    AvailCountry(name: 'Sierra Leone', code: 'SL', phoneCode: '+232', flag: '🇸🇱'),
    AvailCountry(name: 'South Africa', code: 'ZA', phoneCode: '+27', flag: '🇿🇦'),
    AvailCountry(name: 'Tanzania', code: 'TZ', phoneCode: '+255', flag: '🇹🇿'),
    AvailCountry(name: 'Togo', code: 'TG', phoneCode: '+228', flag: '🇹🇬'),
    AvailCountry(name: 'Uganda', code: 'UG', phoneCode: '+256', flag: '🇺🇬'),
    AvailCountry(name: 'Zambia', code: 'ZM', phoneCode: '+260', flag: '🇿🇲'),
    AvailCountry(name: 'Zimbabwe', code: 'ZW', phoneCode: '+263', flag: '🇿🇼'),
  ];

  static const List<AvailCountry> momoCountries = [
    AvailCountry(name: 'Ghana', code: 'GH', phoneCode: '+233', flag: '🇬🇭'),
    AvailCountry(name: 'Nigeria', code: 'NG', phoneCode: '+234', flag: '🇳🇬'),
    AvailCountry(name: 'Uganda', code: 'UG', phoneCode: '+256', flag: '🇺🇬'),
    AvailCountry(name: 'Rwanda', code: 'RW', phoneCode: '+250', flag: '🇷🇼'),
    AvailCountry(name: 'Zambia', code: 'ZM', phoneCode: '+260', flag: '🇿🇲'),
    AvailCountry(name: 'South Africa', code: 'ZA', phoneCode: '+27', flag: '🇿🇦'),
    AvailCountry(name: 'Ivory Coast', code: 'CI', phoneCode: '+225', flag: '🇨🇮'),
    AvailCountry(name: 'Zimbabwe', code: 'ZW', phoneCode: '+263', flag: '🇿🇼'),
  ];
}
