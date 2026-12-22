import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/api_service.dart';
import '../services/auth_storage.dart';
import '../services/location_service.dart';
import '../theme/app_theme.dart';
import '../utils/app_haptics.dart';
import '../utils/indian_states.dart';
import '../utils/password_helper.dart';
import '../widgets/common_widgets.dart';
import '../widgets/custom_button.dart';

class OwnerSetupScreen extends StatefulWidget {
  final VoidCallback onBack;
  final VoidCallback onComplete;

  const OwnerSetupScreen({
    super.key,
    required this.onBack,
    required this.onComplete,
  });

  @override
  State<OwnerSetupScreen> createState() => _OwnerSetupScreenState();
}

class _OwnerSetupScreenState extends State<OwnerSetupScreen> {
  final TextEditingController _ownerNameController = TextEditingController();
  final TextEditingController _mobileController = TextEditingController();
  final TextEditingController _libraryNameController = TextEditingController();
  final TextEditingController _cityController = TextEditingController();
  final TextEditingController _districtController = TextEditingController();
  final TextEditingController _pincodeController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();
  final TextEditingController _seatCapacityController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController = TextEditingController();
  bool _hasExistingPhone = false;
  bool _hasExistingPassword = false;
  bool _checkingMobile = false;
  bool _mobileVerifiedAvailable = false;
  String? _verifiedMobileValue;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;

  String? _selectedState;
  double? _detectedLatitude;
  double? _detectedLongitude;
  bool _isDetectingLocation = false;
  DateTime? _openingDate;
  bool _isLoading = false;

  String? _ownerNameError;
  String? _mobileError;
  String? _libraryNameError;
  String? _cityError;
  String? _districtError;
  String? _stateError;
  String? _pincodeError;
  String? _addressError;
  String? _seatCapacityError;
  String? _passwordError;
  String? _confirmPasswordError;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    final name = await AuthStorage.getUserName();
    final phone = await AuthStorage.getPhone();
    final hasPwd = await AuthStorage.getHasPassword();
    if (mounted) {
      setState(() {
        if (name != null && name.trim().isNotEmpty) {
          _ownerNameController.text = name.trim();
        }
        if (phone != null && phone.trim().isNotEmpty && phone.replaceAll(RegExp(r'\D'), '').length >= 10) {
          _mobileController.text = phone.trim();
          _hasExistingPhone = true;
        }
        _hasExistingPassword = hasPwd;
      });
    }
  }

  @override
  void dispose() {
    _ownerNameController.dispose();
    _mobileController.dispose();
    _libraryNameController.dispose();
    _cityController.dispose();
    _districtController.dispose();
    _pincodeController.dispose();
    _addressController.dispose();
    _seatCapacityController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _verifyMobileAvailability(String phone) async {
    if (!RegExp(r'^[6-9]\d{9}$').hasMatch(phone)) return;
    setState(() {
      _checkingMobile = true;
      _mobileVerifiedAvailable = false;
      _mobileError = null;
    });
    final res = await ApiService.checkMobileAvailability(phone);
    if (!mounted || _mobileController.text.trim() != phone) return;
    if (res.success && res.data != null) {
      final avail = res.data!['available'] == true;
      setState(() {
        _checkingMobile = false;
        _verifiedMobileValue = phone;
        _mobileVerifiedAvailable = avail;
        _mobileError = avail ? null : (res.data!['message']?.toString() ?? 'This mobile number is already registered.');
      });
    } else {
      setState(() => _checkingMobile = false);
    }
  }

  Future<void> _autoDetectLocation() async {
    setState(() => _isDetectingLocation = true);
    AppHaptics.selection();

    try {
      final loc = await LocationService.getCurrentPosition();
      if (!mounted) return;

      if (!loc.isSuccess || loc.position == null) {
        setState(() => _isDetectingLocation = false);
        AppHaptics.warning();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(loc.errorMessage ?? 'Could not detect location. Please check GPS & permissions.'),
            backgroundColor: AppColors.rose600,
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }

      final lat = loc.latitude!;
      final lng = loc.longitude!;
      final place = await LocationService.reverseGeocodeCoordinates(lat, lng);
      if (!mounted) return;

      setState(() {
        _isDetectingLocation = false;
        _detectedLatitude = lat;
        _detectedLongitude = lng;

        if (place != null) {
          if (place.city != null && place.city!.isNotEmpty) {
            _cityController.text = place.city!;
            _cityError = null;
          }
          if (place.district != null && place.district!.isNotEmpty) {
            _districtController.text = place.district!;
            _districtError = null;
          } else if (place.area != null && place.area!.isNotEmpty) {
            _districtController.text = place.area!;
            _districtError = null;
          }
          if (place.state != null && place.state!.isNotEmpty) {
            final normalized = IndianStates.normalize(place.state);
            if (normalized != null && IndianStates.all.contains(normalized)) {
              _selectedState = normalized;
              _stateError = null;
            }
          }
          if (place.pincode != null && place.pincode!.isNotEmpty) {
            _pincodeController.text = place.pincode!;
            _pincodeError = null;
          }
        }
      });

      AppHaptics.success();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  place != null && place.city != null
                      ? 'Location detected (${place.city})! City, District, State & PIN filled. You can edit them anytime.'
                      : 'GPS location captured! City, District, State & PIN filled.',
                ),
              ),
            ],
          ),
          backgroundColor: AppColors.secondary,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isDetectingLocation = false);
      AppHaptics.warning();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to detect location: $e'),
          backgroundColor: AppColors.rose600,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  bool _validateForm() {
    bool isValid = true;
    final owner = _ownerNameController.text.trim();
    final lib = _libraryNameController.text.trim();
    final city = _cityController.text.trim();
    final district = _districtController.text.trim();
    final pin = _pincodeController.text.trim();
    final addr = _addressController.text.trim();
    final seatsStr = _seatCapacityController.text.trim();
    final seats = int.tryParse(seatsStr);

    setState(() {
      // 1. Owner Name validation
      if (owner.isEmpty) {
        _ownerNameError = 'Owner full name is required';
        isValid = false;
      } else if (owner.length < 3) {
        _ownerNameError = 'Full name must be at least 3 characters';
        isValid = false;
      } else if (!RegExp(r"^[a-zA-Z\s\.]+$").hasMatch(owner)) {
        _ownerNameError = 'Name must only contain letters and spaces';
        isValid = false;
      } else {
        _ownerNameError = null;
      }

      // 1b. Mobile validation (if not already provided)
      final phone = _mobileController.text.trim();
      if (!_hasExistingPhone) {
        if (phone.isEmpty) {
          _mobileError = 'Your mobile number is required';
          isValid = false;
        } else if (phone.length != 10) {
          _mobileError = 'Mobile number must be exactly 10 digits';
          isValid = false;
        } else if (!RegExp(r'^[6-9]\d{9}$').hasMatch(phone)) {
          _mobileError = 'Number must start with 6, 7, 8, or 9';
          isValid = false;
        } else if (_verifiedMobileValue == phone && !_mobileVerifiedAvailable && _mobileError != null) {
          isValid = false;
        } else {
          _mobileError = null;
        }
      }

      // 2. Library Name validation
      if (lib.isEmpty) {
        _libraryNameError = 'Library name is required';
        isValid = false;
      } else if (lib.length < 3) {
        _libraryNameError = 'Library name must be at least 3 characters';
        isValid = false;
      } else {
        _libraryNameError = null;
      }

      // 3. City validation
      if (city.isEmpty) {
        _cityError = 'City name is required';
        isValid = false;
      } else {
        _cityError = null;
      }

      // 3b. District / Area validation
      if (district.isEmpty) {
        _districtError = 'District / Area is required';
        isValid = false;
      } else {
        _districtError = null;
      }

      // 3c. State validation
      if (_selectedState == null || _selectedState!.isEmpty) {
        _stateError = 'Please select a state';
        isValid = false;
      } else {
        _stateError = null;
      }

      // 3d. PIN code validation
      if (pin.isNotEmpty && (pin.length != 6 || int.tryParse(pin) == null)) {
        _pincodeError = 'Enter a valid 6-digit PIN code';
        isValid = false;
      } else {
        _pincodeError = null;
      }

      // 4. Address validation
      if (addr.isEmpty) {
        _addressError = 'Street / Building / Landmark is required';
        isValid = false;
      } else if (addr.length < 5) {
        _addressError = 'Please enter a complete address (min 5 chars)';
        isValid = false;
      } else {
        _addressError = null;
      }

      // 5. Seat Capacity validation
      if (seatsStr.isEmpty) {
        _seatCapacityError = 'Seat capacity is required';
        isValid = false;
      } else if (seats == null || seats <= 0) {
        _seatCapacityError = 'Seat capacity must be a positive number greater than 0';
        isValid = false;
      } else if (seats > 1000) {
        _seatCapacityError = 'Maximum allowed seat capacity per library is 1000';
        isValid = false;
      } else {
        _seatCapacityError = null;
      }

      // 6. Mandatory Strong Password Validation
      if (!_hasExistingPassword) {
        final pwdErr = PasswordHelper.validateStrongPassword(_passwordController.text);
        if (pwdErr != null) {
          _passwordError = pwdErr;
          isValid = false;
        } else {
          _passwordError = null;
        }
        final confirm = _confirmPasswordController.text;
        if (confirm.isEmpty) {
          _confirmPasswordError = 'Please confirm your password';
          isValid = false;
        } else if (confirm != _passwordController.text) {
          _confirmPasswordError = 'Passwords do not match';
          isValid = false;
        } else {
          _confirmPasswordError = null;
        }
      }
    });

    return isValid;
  }

  Future<void> _handleSubmit() async {
    if (!_validateForm()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please correct the highlighted form errors'),
          backgroundColor: AppColors.rose600,
        ),
      );
      return;
    }

    final ownerName = _ownerNameController.text.trim();
    final libraryName = _libraryNameController.text.trim();
    final streetAddress = _addressController.text.trim();
    final city = _cityController.text.trim();
    final district = _districtController.text.trim();
    final state = _selectedState;
    final pincode = _pincodeController.text.trim();
    final seats = int.parse(_seatCapacityController.text.trim());

    // Format full combined address
    final addressParts = [
      streetAddress,
      if (district.isNotEmpty && !streetAddress.toLowerCase().contains(district.toLowerCase())) district,
      city,
      if (state != null && state.isNotEmpty) state,
      if (pincode.isNotEmpty) pincode,
    ];
    final fullFormattedAddress = addressParts.join(', ');

    setState(() => _isLoading = true);

    try {
      final res = await ApiService.ownerSetup(
        ownerName: ownerName,
        libraryName: libraryName,
        address: fullFormattedAddress,
        city: city,
        state: state,
        district: district,
        pincode: pincode,
        totalSeats: seats,
        latitude: _detectedLatitude,
        longitude: _detectedLongitude,
        mobile: !_hasExistingPhone ? _mobileController.text.trim() : null,
        password: _hasExistingPassword ? null : _passwordController.text,
      );

      if (!mounted) return;
      setState(() => _isLoading = false);

      if (res.success) {
        if (!_hasExistingPhone) {
          await AuthStorage.savePhone(_mobileController.text.trim());
        }
        await AuthStorage.saveOwnerProfile(
          ownerName: ownerName,
          libraryName: libraryName,
          address: fullFormattedAddress,
          city: city,
          totalSeats: seats,
        );

        // Sync with library business profile
        try {
          await ApiService.updateOwnerBusinessProfile(
            area: district,
            state: state,
            pincode: pincode,
            address: fullFormattedAddress,
          );
        } catch (_) {}

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Library registered and seats generated! 🎉'),
            backgroundColor: AppColors.secondary,
          ),
        );
        widget.onComplete();
      } else {
        if (res.code == 'PHONE_ALREADY_REGISTERED' ||
            (res.message ?? '').toLowerCase().contains('already registered')) {
          setState(() {
            _mobileVerifiedAvailable = false;
            _mobileError = res.message ?? 'This mobile number is already registered.';
          });
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res.message ?? 'Registration failed. Please try again.'),
            backgroundColor: AppColors.rose600,
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Server connection error. Please try again.'),
          backgroundColor: AppColors.rose600,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.slate50,
      body: SafeArea(
        child: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          behavior: HitTestBehavior.opaque,
          child: Column(
            children: [
              BackBar(onBack: widget.onBack, step: 'Owner setup'),
              Expanded(
                child: SingleChildScrollView(
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 8),
                      const Text(
                        'Set up your library',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          color: AppColors.slate900,
                          letterSpacing: -0.6,
                        ),
                      ),
                    const SizedBox(height: 6),
                    const Text(
                      'Just the essentials for now. Desks and entrance standee QR will be created automatically.',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.slate500,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 24),

                    FormFieldWidget(
                      controller: _ownerNameController,
                      label: 'Owner Full Name *',
                      placeholder: 'e.g. Rajesh Kumar',
                      errorText: _ownerNameError,
                      onChanged: (val) {
                        if (_ownerNameError != null) setState(() => _ownerNameError = null);
                      },
                    ),
                    if (!_hasExistingPhone) ...[
                      const SizedBox(height: 16),
                      FormFieldWidget(
                        controller: _mobileController,
                        label: 'Your Mobile Number *',
                        placeholder: '10-digit mobile number',
                        prefix: '+91',
                        keyboardType: TextInputType.phone,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(10),
                        ],
                        errorText: _mobileError,
                        suffixIcon: _checkingMobile
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
                                ),
                              )
                            : (_mobileVerifiedAvailable && _mobileError == null
                                ? const Icon(Icons.verified_rounded, color: AppColors.emerald600, size: 20)
                                : null),
                        onChanged: (val) {
                          final clean = val.trim();
                          setState(() {
                            _mobileError = null;
                            if (clean != _verifiedMobileValue) {
                              _mobileVerifiedAvailable = false;
                            }
                          });
                          if (clean.length == 10 && RegExp(r'^[6-9]\d{9}$').hasMatch(clean)) {
                            _verifyMobileAvailability(clean);
                          }
                        },
                      ),
                      if (_mobileVerifiedAvailable && _mobileError == null) ...[
                        const SizedBox(height: 5),
                        const Row(
                          children: [
                            Icon(Icons.check_circle_outline_rounded, size: 13, color: AppColors.emerald700),
                            SizedBox(width: 4),
                            Text(
                              'Mobile number verified & available',
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.emerald700),
                            ),
                          ],
                        ),
                      ],
                    ],
                    const SizedBox(height: 16),

                    FormFieldWidget(
                      controller: _libraryNameController,
                      label: 'Library Name *',
                      placeholder: 'e.g. Saraswati Study Hub',
                      errorText: _libraryNameError,
                      onChanged: (val) {
                        if (_libraryNameError != null) setState(() => _libraryNameError = null);
                      },
                    ),
                    const SizedBox(height: 16),

                    // ------------------------------------------------------------------
                    // Location & Address Card with Auto-Detect Location CTA
                    // ------------------------------------------------------------------
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.primary.withValues(alpha: 0.25), width: 1.2),
                      ),
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.location_on_rounded, size: 20, color: AppColors.primary),
                              const SizedBox(width: 8),
                              const Expanded(
                                child: Text(
                                  'Library Location',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.slate900,
                                  ),
                                ),
                              ),
                              if (_detectedLatitude != null && _detectedLongitude != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: AppColors.emerald50,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: AppColors.emerald500),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.gps_fixed_rounded, size: 12, color: AppColors.emerald600),
                                      SizedBox(width: 4),
                                      Text(
                                        'GPS Captured',
                                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.emerald700),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Auto-detect your location to fill City, District, State & PIN Code. You only need to type your street/building address.',
                            style: TextStyle(fontSize: 12, color: AppColors.slate500, height: 1.35),
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: _isDetectingLocation ? null : _autoDetectLocation,
                              icon: _isDetectingLocation
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
                                    )
                                  : const Icon(Icons.my_location_rounded, size: 18, color: AppColors.primary),
                              label: Text(
                                _isDetectingLocation ? 'Detecting GPS & Address...' : 'Auto-Detect My Location',
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                                side: const BorderSide(color: AppColors.primary, width: 1.5),
                                backgroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    FormFieldWidget(
                      controller: _cityController,
                      label: 'City *',
                      placeholder: 'e.g. Patna, Noida, Lucknow, Jaipur',
                      errorText: _cityError,
                      onChanged: (val) {
                        if (_cityError != null) setState(() => _cityError = null);
                      },
                    ),
                    const SizedBox(height: 16),

                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: FormFieldWidget(
                            controller: _districtController,
                            label: 'District / Area *',
                            placeholder: 'e.g. Kankarbagh',
                            errorText: _districtError,
                            onChanged: (val) {
                              if (_districtError != null) setState(() => _districtError = null);
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FormFieldWidget(
                            controller: _pincodeController,
                            label: 'PIN Code',
                            placeholder: 'e.g. 800020',
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(6),
                            ],
                            errorText: _pincodeError,
                            onChanged: (val) {
                              if (_pincodeError != null) setState(() => _pincodeError = null);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    DropdownFieldWidget(
                      label: 'State *',
                      hint: 'Select State',
                      value: (_selectedState != null && IndianStates.all.contains(_selectedState))
                          ? _selectedState
                          : null,
                      items: IndianStates.all,
                      errorText: _stateError,
                      onChanged: (val) {
                        setState(() {
                          _selectedState = val;
                          _stateError = null;
                        });
                      },
                    ),
                    const SizedBox(height: 16),

                    FormFieldWidget(
                      controller: _addressController,
                      label: 'Street / Building / Landmark Address *',
                      placeholder: 'e.g. 2nd Floor, Sai Complex, Opposite Metro Pillar 42',
                      errorText: _addressError,
                      onChanged: (val) {
                        if (_addressError != null) setState(() => _addressError = null);
                      },
                    ),
                    const SizedBox(height: 16),

                    FormFieldWidget(
                      controller: _seatCapacityController,
                      label: 'Total Seat Capacity *',
                      placeholder: 'e.g. 60',
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _handleSubmit(),
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(4),
                      ],
                      errorText: _seatCapacityError,
                      onChanged: (val) {
                        if (_seatCapacityError != null) setState(() => _seatCapacityError = null);
                      },
                    ),
                    const SizedBox(height: 16),

                    DateFieldWidget(
                      label: 'Establishment / Opening Date',
                      selectedDate: _openingDate,
                      placeholder: 'Select opening date (optional)',
                      onDateSelected: (date) {
                        setState(() => _openingDate = date);
                      },
                    ),

                    if (!_hasExistingPassword) ...[
                      const SizedBox(height: 16),
                      FormFieldWidget(
                        controller: _passwordController,
                        label: 'Create Strong Password *',
                        placeholder: 'Min 8 chars, upper, lower, number, symbol',
                        obscureText: _obscurePassword,
                        textInputAction: TextInputAction.next,
                        errorText: _passwordError,
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                            size: 18,
                            color: AppColors.slate500,
                          ),
                          onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                        ),
                        onChanged: (_) => setState(() => _passwordError = null),
                      ),
                      const SizedBox(height: 10),
                      PasswordRulesChecklist(password: _passwordController.text),
                      const SizedBox(height: 16),
                      FormFieldWidget(
                        controller: _confirmPasswordController,
                        label: 'Confirm Password *',
                        placeholder: 'Re-enter your password',
                        obscureText: _obscureConfirm,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _handleSubmit(),
                        errorText: _confirmPasswordError,
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureConfirm ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                            size: 18,
                            color: AppColors.slate500,
                          ),
                          onPressed: () => setState(() => _obscureConfirm = !_obscureConfirm),
                        ),
                        onChanged: (_) {
                          if (_confirmPasswordError != null) setState(() => _confirmPasswordError = null);
                        },
                      ),
                    ],

                    const SizedBox(height: 32),
                    CustomButton(
                      label: _isLoading ? 'Setting up...' : 'Complete Setup',
                      trailing: _isLoading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.arrow_forward_ios, size: 16, color: Colors.white),
                      onPressed: _isLoading ? null : _handleSubmit,
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
}
