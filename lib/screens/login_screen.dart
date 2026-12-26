import 'package:flutter/material.dart';
import '../state/vanet_controller.dart';
import '../theme/vanet_theme.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.controller});

  final VanetController controller;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _isRegister = false;
  bool _isLoading = false;
  String? _errorMsg;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _isLoading = true;
      _errorMsg = null;
    });

    final res = await widget.controller.signInOrRegister(
      name: _nameCtrl.text,
      email: _emailCtrl.text,
      password: _passCtrl.text,
      isRegister: _isRegister,
    );

    if (!mounted) return;
    setState(() {
      _isLoading = false;
      if (!res.success) {
        _errorMsg = res.message;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final busy = _isLoading;

    return Scaffold(
      backgroundColor: VanetColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 16),
              Center(
                child: Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [
                      BoxShadow(
                        color: VanetColors.navyBar.withValues(alpha: 0.14),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: Image.asset(
                      'assets/images/app_logo.png',
                      width: 96,
                      height: 96,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'TrafficSense GPS',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: VanetColors.navyBar,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Intelligent Traffic Monitoring & AI Congestion Analysis',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  color: VanetColors.textMuted,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                  _featurePill(Icons.videocam_off_outlined, 'No CCTV Needed'),
                  _featurePill(Icons.hub_outlined, 'DBSCAN Clustering'),
                  _featurePill(Icons.gps_fixed_rounded, 'Consent GPS'),
                ],
              ),
              const SizedBox(height: 16),

              // Gmail Login Card
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: VanetColors.border),
                ),
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: ChoiceChip(
                            label: const Center(child: Text('Sign In')),
                            selected: !_isRegister,
                            onSelected: (_) =>
                                setState(() => _isRegister = false),
                            selectedColor: VanetColors.softBlueBg,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ChoiceChip(
                            label: const Center(child: Text('Register')),
                            selected: _isRegister,
                            onSelected: (_) =>
                                setState(() => _isRegister = true),
                            selectedColor: VanetColors.softBlueBg,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (_isRegister) ...[
                      TextField(
                        controller: _nameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Driver Name',
                          hintText: 'Alex',
                          prefixIcon: Icon(Icons.person_outline),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Gmail',
                        hintText: 'driver@gmail.com',
                        prefixIcon: Icon(Icons.email_outlined),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _passCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Password',
                        hintText: 'Minimum 6 characters',
                        prefixIcon: Icon(Icons.lock_outline),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    if (_errorMsg != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        _errorMsg!,
                        style: const TextStyle(
                          color: VanetColors.alertRed,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: busy ? null : _submit,
                      child: _isLoading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(_isRegister ? 'Create Account' : 'Sign In'),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: busy
                          ? null
                          : () => widget.controller.signInAsGuestAnalyst(),
                      icon: const Icon(Icons.explore_rounded, size: 18),
                      label: const Text('Explore Public GPS Datasets (Demo)'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: VanetColors.navyBar,
                        side: const BorderSide(color: Color(0xFFBFDBFE)),
                        minimumSize: const Size(double.infinity, 44),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: VanetColors.softBlueBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.verified_user_outlined,
                      color: VanetColors.navyBar,
                      size: 20,
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Explicit Consent: TrafficSense GPS only collects latitude, longitude, speed, and timestamps when consent is enabled — zero CCTV cameras or roadside sensors required.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: VanetColors.textDark,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _featurePill(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: VanetColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: VanetColors.primaryBlue),
          const SizedBox(width: 4),
          Text(
            text,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: VanetColors.navyBar,
            ),
          ),
        ],
      ),
    );
  }
}
