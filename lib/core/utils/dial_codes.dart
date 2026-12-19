/// ISO country for dial codes that several countries share, so pickers show
/// the expected flag (US for +1, not Canada). Other codes are unique enough
/// for the picker to resolve on its own.
const Map<String, String> _primaryCountryForDialCode = {
  '+1': 'US',
  '+7': 'RU',
  '+44': 'GB',
  '+47': 'NO',
  '+61': 'AU',
  '+262': 'RE',
  '+290': 'SH',
  '+358': 'FI',
  '+590': 'GP',
  '+599': 'CW',
};

/// Value for `CountryCodePicker.initialSelection` given a dial code.
String pickerSelectionForDialCode(String dialCode) =>
    _primaryCountryForDialCode[dialCode] ?? dialCode;
