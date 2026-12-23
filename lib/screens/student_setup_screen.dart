import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/api_service.dart';
import '../services/auth_storage.dart';
import '../services/location_service.dart';
import '../theme/app_theme.dart';
import '../utils/indian_states.dart';
import '../utils/password_helper.dart';
import '../widgets/common_widgets.dart';
import '../widgets/custom_button.dart';

class StudentSetupScreen extends StatefulWidget {
  final VoidCallback onBack;
  final VoidCallback onComplete;

  const StudentSetupScreen({
    super.key,
    required this.onBack,
    required this.onComplete,
  });

  @override
  State<StudentSetupScreen> createState() => _StudentSetupScreenState();
}

class _StudentSetupScreenState extends State<StudentSetupScreen> {
  final TextEditingController _fullNameController = TextEditingController();
  final TextEditingController _mobileController = TextEditingController();
  final TextEditingController _emergencyContactController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();
  final TextEditingController _cityController = TextEditingController();
  final TextEditingController _pincodeController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController = TextEditingController();
  bool _hasExistingPhone = false;
  bool _hasExistingPassword = false;
  bool _checkingMobile = false;
  bool _mobileVerifiedAvailable = false;
  String? _verifiedMobileValue;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _isDetectingLocation = false;

  String? _selectedExam;
  String? _selectedGender;
  String? _selectedState;
  double? _detectedLat;
  double? _detectedLng;
  DateTime? _dob;
  bool _isLoading = false;

  String? _nameError;
  String? _mobileError;
  String? _examError;
  String? _dobError;
  String? _emergencyError;
  String? _genderError;
  String? _addressError;
  String? _cityError;
  String? _pincodeError;
  String? _stateError;
  String? _passwordError;
  String? _confirmPasswordError;

  final List<String> _exams = const [
    'UPSC',
    'BPSC / State PSC',
    'SSC CGL / CHSL',
    'Banking / IBPS',
    'CA / CS',
    'NEET / JEE',
    'Law / CLAT',
    'Other Competitive',
  ];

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
          _fullNameController.text = name.trim();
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
    _fullNameController.dispose();
    _mobileController.dispose();
    _emergencyContactController.dispose();
    _addressController.dispose();
    _cityController.dispose();
    _pincodeController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _autoDetectLocation() async {
    if (_isDetectingLocation) return;
    setState(() => _isDetectingLocation = true);
    try {
      final place = await LocationService.getCurrentPlace(promptIfNeeded: true);
      if (!mounted) return;
      setState(() {
        _isDetectingLocation = false;
        if (place != null) {
          _detectedLat = place.latitude;
          _detectedLng = place.longitude;
          final parts = <String>[
            if (place.area != null && place.area!.trim().isNotEmpty) place.area!.trim(),
            if (place.district != null && place.district!.trim().isNotEmpty && place.district != place.city)
              place.district!.trim(),
          ];
          if (parts.isNotEmpty && _addressController.text.trim().isEmpty) {
            _addressController.text = parts.join(', ');
            _addressError = null;
          }
          if (place.city != null && place.city!.trim().isNotEmpty) {
            _cityController.text = place.city!.trim();
            _cityError = null;
          }
          if (place.pincode != null && place.pincode!.trim().isNotEmpty) {
            _pincodeController.text = place.pincode!.trim();
            _pincodeError = null;
          }
          if (place.state != null && place.state!.trim().isNotEmpty) {
            final normalized = IndianStates.normalize(place.state);
            if (normalized != null && IndianStates.all.contains(normalized)) {
              _selectedState = normalized;
              _stateError = null;
            }
          }
        }
      });
      if (!mounted) return;
      if (place != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              place.city != null ? 'Location detected (${place.city})!' : 'Location coordinates captured!',
            ),
            backgroundColor: AppColors.secondary,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not detect GPS location. Please enter your address below.'),
            backgroundColor: AppColors.orange600,
          ),
        );
      }
    } catch (_) {
      if (mounted) setState(() => _isDetectingLocation = false);
    }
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

  bool _validateForm() {
    bool isValid = true;
    final name = _fullNameController.text.trim();
    final emergency = _emergencyContactController.text.trim();

    setState(() {
      // 1. Full Name Validation
      if (name.isEmpty) {
        _nameError = 'Full name is required';
        isValid = false;
      } else if (name.length < 3) {
        _nameError = 'Name must be at least 3 characters long';
        isValid = false;
      } else if (!RegExp(r"^[a-zA-Z\s\.]+$").hasMatch(name)) {
        _nameError = 'Name must only contain letters and spaces';
        isValid = false;
      } else {
        _nameError = null;
      }

      // 2. Mobile Number Validation (if new user without phone)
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

      // 3. Target Exam, DOB & Gender Validation
      if (_selectedExam == null || _selectedExam!.trim().isEmpty) {
        _examError = 'Please select your target exam';
        isValid = false;
      } else {
        _examError = null;
      }

      if (_dob == null) {
        _dobError = 'Please select your date of birth';
        isValid = false;
      } else {
        _dobError = null;
      }

      // 4. Emergency Contact Validation
      if (emergency.isEmpty) {
        _emergencyError = 'Emergency contact is required';
        isValid = false;
      } else if (emergency.length != 10) {
        _emergencyError = 'Mobile number must be exactly 10 digits';
        isValid = false;
      } else if (!RegExp(r'^[6-9]\d{9}$').hasMatch(emergency)) {
        _emergencyError = 'Number must start with 6, 7, 8, or 9';
        isValid = false;
      } else {
        _emergencyError = null;
      }

      if (_selectedGender == null || _selectedGender!.trim().isEmpty) {
        _genderError = 'Please select your gender';
        isValid = false;
      } else {
        _genderError = null;
      }

      // 5. Address & Location Validation (for Near Me library discovery)
      final addr = _addressController.text.trim();
      final city = _cityController.text.trim();
      final pin = _pincodeController.text.trim();
      if (addr.isEmpty) {
        _addressError = 'Address / locality is required';
        isValid = false;
      } else if (addr.length < 3) {
        _addressError = 'Please enter a valid address or locality';
        isValid = false;
      } else {
        _addressError = null;
      }

      if (city.isEmpty) {
        _cityError = 'City / town is required';
        isValid = false;
      } else {
        _cityError = null;
      }

      if (pin.isEmpty) {
        _pincodeError = '6-digit PIN code is required';
        isValid = false;
      } else if (!RegExp(r'^\d{6}$').hasMatch(pin)) {
        _pincodeError = 'Enter a valid 6-digit PIN code';
        isValid = false;
      } else {
        _pincodeError = null;
      }

      if (_selectedState == null || _selectedState!.trim().isEmpty) {
        _stateError = 'Please select your state';
        isValid = false;
      } else {
        _stateError = null;
      }

      // 4. Mandatory Strong Password Validation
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

    final name = _fullNameController.text.trim();
    final emergency = _emergencyContactController.text.trim();
    final address = _addressController.text.trim();
    final city = _cityController.text.trim();
    final pincode = _pincodeController.text.trim();

    setState(() => _isLoading = true);

    try {
      final res = await ApiService.studentSetup(
        fullName: name,
        examCategory: _selectedExam!,
        emergencyContact: emergency,
        gender: _selectedGender!,
        mobile: _hasExistingPhone ? null : _mobileController.text.trim(),
        password: _hasExistingPassword ? null : _passwordController.text,
        address: address,
        city: city,
        state: _selectedState,
        pincode: pincode,
        latitude: _detectedLat,
        longitude: _detectedLng,
      );

      if (!mounted) return;
      setState(() => _isLoading = false);

      if (res.success) {
        if (!_hasExistingPhone && _mobileController.text.trim().isNotEmpty) {
          await AuthStorage.savePhone(_mobileController.text.trim());
        }
        await AuthStorage.saveStudentProfile(
          fullName: name,
          examCategory: _selectedExam!,
          emergencyContact: emergency,
          gender: _selectedGender!,
          studentCode: res.data?['studentCode']?.toString(),
          address: address,
          city: city,
          state: _selectedState,
          pincode: pincode,
          latitude: _detectedLat,
          longitude: _detectedLng,
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profile setup completed! 🎓'),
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
            content: Text(res.message ?? 'Setup failed. Please try again.'),
            backgroundColor: AppColors.rose600,
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Connection failed. Please check your internet.'),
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
              BackBar(onBack: widget.onBack, step: 'Student setup'),
              Expanded(
                child: SingleChildScrollView(
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 8),
                      const Text(
                        'Tell us about you',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          color: AppColors.slate900,
                          letterSpacing: -0.6,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'This helps libraries prepare the right study environment and quiet zones.',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.slate500,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 24),

                      FormFieldWidget(
                        controller: _fullNameController,
                        label: 'Student Full Name *',
                        placeholder: 'e.g. Aarav Kumar',
                        textInputAction: TextInputAction.next,
                        errorText: _nameError,
                        onChanged: (val) {
                          if (_nameError != null) setState(() => _nameError = null);
                        },
                      ),
                      const SizedBox(height: 18),

                      if (!_hasExistingPhone) ...[
                        FormFieldWidget(
                          controller: _mobileController,
                          label: 'Your Mobile Number *',
                          placeholder: '98765 43210',
                          prefix: '+91',
                          keyboardType: TextInputType.phone,
                          textInputAction: TextInputAction.next,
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
                        const SizedBox(height: 18),
                      ],

                      DropdownFieldWidget(
                        label: 'Target Exam / Preparation *',
                        hint: 'Select target exam',
                        value: _selectedExam,
                        items: _exams,
                        errorText: _examError,
                        onChanged: (val) {
                          if (val != null) {
                            setState(() {
                              _selectedExam = val;
                              _examError = null;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 18),

                      DateFieldWidget(
                        label: 'Date of Birth *',
                        selectedDate: _dob,
                        placeholder: 'Select date of birth',
                        errorText: _dobError,
                        firstDate: DateTime(1980),
                        lastDate: DateTime.now(),
                        onDateSelected: (date) {
                          setState(() {
                            _dob = date;
                            _dobError = null;
                          });
                        },
                      ),
                      const SizedBox(height: 18),

                      FormFieldWidget(
                        controller: _emergencyContactController,
                        label: 'Emergency / Guardian Contact *',
                        placeholder: '98765 43210',
                        prefix: '+91',
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _handleSubmit(),
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(10),
                        ],
                        errorText: _emergencyError,
                        onChanged: (val) {
                          if (_emergencyError != null) setState(() => _emergencyError = null);
                        },
                      ),
                      const SizedBox(height: 18),

                      SelectorWidget(
                        label: 'Gender *',
                        items: const ['Male', 'Female', 'Other'],
                        value: _selectedGender,
                        errorText: _genderError,
                        onChanged: (val) => setState(() {
                          _selectedGender = val;
                          _genderError = null;
                        }),
                      ),

                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.primaryLight.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.indigo100),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.near_me_rounded, size: 17, color: AppColors.primary),
                                SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Your Address (for Near Me Libraries)',
                                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.slate900),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Used to automatically discover study libraries near you.',
                              style: TextStyle(fontSize: 11.5, color: AppColors.slate600),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: _isDetectingLocation ? null : _autoDetectLocation,
                                icon: _isDetectingLocation
                                    ? const SizedBox(
                                        width: 15,
                                        height: 15,
                                        child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
                                      )
                                    : const Icon(Icons.my_location_rounded, size: 16, color: AppColors.primary),
                                label: Text(
                                  _isDetectingLocation ? 'Detecting Location...' : 'Auto-Detect My Location',
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.primary),
                                ),
                                style: OutlinedButton.styleFrom(
                                  backgroundColor: Colors.white,
                                  side: const BorderSide(color: AppColors.primary),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      FormFieldWidget(
                        controller: _addressController,
                        label: 'Current Address / Area *',
                        placeholder: 'e.g. Boring Road, Near Sai Mandir',
                        textInputAction: TextInputAction.next,
                        errorText: _addressError,
                        onChanged: (_) {
                          if (_addressError != null) setState(() => _addressError = null);
                        },
                      ),
                      const SizedBox(height: 14),

                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: FormFieldWidget(
                              controller: _cityController,
                              label: 'City / Town *',
                              placeholder: 'e.g. Patna',
                              textInputAction: TextInputAction.next,
                              errorText: _cityError,
                              onChanged: (_) {
                                if (_cityError != null) setState(() => _cityError = null);
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: FormFieldWidget(
                              controller: _pincodeController,
                              label: 'PIN Code *',
                              placeholder: 'e.g. 800001',
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.next,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(6),
                              ],
                              errorText: _pincodeError,
                              onChanged: (_) {
                                if (_pincodeError != null) setState(() => _pincodeError = null);
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      DropdownFieldWidget(
                        label: 'State *',
                        hint: 'Select State',
                        value: (_selectedState != null && IndianStates.all.contains(_selectedState)) ? _selectedState : null,
                        items: IndianStates.all,
                        errorText: _stateError,
                        onChanged: (val) => setState(() {
                          _selectedState = val;
                          _stateError = null;
                        }),
                      ),

                      if (!_hasExistingPassword) ...[
                        const SizedBox(height: 18),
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
                        const SizedBox(height: 18),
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
                        label: _isLoading ? 'Saving profile...' : 'Save & Continue',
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
