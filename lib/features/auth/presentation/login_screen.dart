import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import 'post_auth_router.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with WidgetsBindingObserver {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _isLoading = false;
  String? _errorMessage;
  String? _successMessage;
  StreamSubscription<AuthState>? _authSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _errorMessage = AuthService.consumeLastAuthError() ??
        AuthService.parseOAuthErrorFromUri(Uri.base);
    if (AuthService.isSupabaseInitialized) {
      _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen((data) async {
        final session = data.session;
        if (session != null && mounted) {
          await AuthService.init();
          if (!mounted) return;
          if (AuthService.isAuthenticated) {
            PostAuthRouter.navigateAfterAuth(context);
          } else {
            final authError = AuthService.consumeLastAuthError();
            if (authError != null && authError.isNotEmpty) {
              setState(() {
                _isLoading = false;
                _errorMessage = authError;
              });
            }
          }
        }
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkSession();
    }
  }

  Future<void> _checkSession() async {
    await AuthService.init();
    if (!mounted) return;
    if (AuthService.isAuthenticated) {
      PostAuthRouter.navigateAfterAuth(context);
      return;
    }
    final authError = AuthService.consumeLastAuthError() ??
        AuthService.parseOAuthErrorFromUri(Uri.base);
    if (authError != null && authError.isNotEmpty) {
      setState(() {
        _isLoading = false;
        _errorMessage = authError;
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authSubscription?.cancel();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleEmailLogin() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (email.isEmpty || !email.contains('@')) {
      setState(() => _errorMessage = 'Vui lòng nhập địa chỉ email hợp lệ.');
      return;
    }
    if (password.isEmpty) {
      setState(() => _errorMessage = 'Vui lòng nhập mật khẩu của bạn.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _successMessage = null;
    });

    HapticService.selection();
    final error = await AuthService.signIn(email, password);

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (error != null) {
      setState(() => _errorMessage = error);
    } else {
      HapticService.success();
      PostAuthRouter.navigateAfterAuth(context);
    }
  }

  Future<void> _handleGoogleLogin() async {
    HapticService.selection();
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await AuthService.signInWithGoogle();
      if (mounted) {
        setState(() => _isLoading = false);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Không thể kết nối đến Google: ${e.toString()}';
        });
      }
    }
  }

  void _handleFacebookLogin() {
    HapticService.selection();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Cổng đăng nhập Facebook hiện chưa được kích hoạt trên hệ thống máy chủ. Vui lòng chọn Google hoặc Email & Mật khẩu.'),
        backgroundColor: Color(0xFFD97706),
      ),
    );
  }

  void _fillDemoAccount() {
    setState(() {
      _emailController.text = 'student@theieltsspells.vn';
      _passwordController.text = 'Student123!@#';
      _errorMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Scaffold(
      backgroundColor: c.canvas,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Logo + Title Header
                  Center(
                    child: Column(
                      children: [
                        Container(
                          width: 68,
                          height: 68,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: c.surface,
                            border: Border.all(color: c.border, width: 1.5),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(c.isDark ? 0.3 : 0.06),
                                blurRadius: 16,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: ClipOval(
                            child: Image.asset(
                              'assets/images/logo.jpg',
                              width: 68,
                              height: 68,
                              cacheWidth: 136,
                              cacheHeight: 136,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Center(
                                child: Text('S', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: c.primaryAction)),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'The IELTS Spells',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: c.textPrimary,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: c.accentSoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'CỔNG HỌC VIÊN',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: c.accentStrong,
                              letterSpacing: 1.0,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 28),

                  // Heading: Chào mừng trở lại
                  Text(
                    'Chào mừng trở lại',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: c.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Đăng nhập để vào không gian học tập, làm bài và theo dõi tiến độ.',
                    style: TextStyle(fontSize: 13.5, color: c.textMuted, height: 1.35),
                  ),

                  const SizedBox(height: 20),

                  // Social OAuth Buttons
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: c.surface,
                            foregroundColor: c.textPrimary,
                            side: BorderSide(color: c.border, width: 1.2),
                          ),
                          onPressed: _handleGoogleLogin,
                          icon: const Text('G', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFFEA4335))),
                          label: Text('Google', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: c.textPrimary)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: c.surface,
                            foregroundColor: c.textPrimary,
                            side: BorderSide(color: c.border, width: 1.2),
                          ),
                          onPressed: _handleFacebookLogin,
                          icon: const Icon(Icons.facebook_rounded, color: Color(0xFF1877F2), size: 22),
                          label: Text('Facebook', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: c.textPrimary)),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 18),

                  // Divider "HOẶC DÙNG EMAIL"
                  Row(
                    children: [
                      Expanded(child: Container(height: 1, color: c.border)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          'HOẶC DÙNG EMAIL',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: c.textSoft, letterSpacing: 0.8),
                        ),
                      ),
                      Expanded(child: Container(height: 1, color: c.border)),
                    ],
                  ),

                  const SizedBox(height: 18),

                  // Error / Success Notices
                  if (_errorMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: c.errorSoft,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: c.error.withOpacity(0.35)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.error_outline_rounded, color: c.error, size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: TextStyle(fontSize: 12.5, color: c.error, height: 1.3),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  if (_successMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: c.successSoft,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: c.success.withOpacity(0.35)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.check_circle_outline_rounded, color: c.success, size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _successMessage!,
                              style: TextStyle(fontSize: 12.5, color: c.success, height: 1.3),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // Email Field
                  TextField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    style: TextStyle(fontSize: 14, color: c.textPrimary),
                    decoration: const InputDecoration(
                      labelText: 'Email học viên',
                      hintText: 'student@theieltsspells.vn',
                      prefixIcon: Icon(Icons.mail_outline_rounded, size: 20),
                      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Password Field
                  TextField(
                    controller: _passwordController,
                    obscureText: _obscurePassword,
                    style: TextStyle(fontSize: 14, color: c.textPrimary),
                    decoration: InputDecoration(
                      labelText: 'Mật khẩu',
                      prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                          size: 20,
                          color: c.textMuted,
                        ),
                        onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    ),
                  ),

                  const SizedBox(height: 6),

                  // Forgot Password Link
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Vui lòng nhập email và chọn "Gửi lại xác nhận" trên bản web hoặc liên hệ giáo viên.')),
                        );
                      },
                      child: Text(
                        'Quên mật khẩu?',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.accentStrong),
                      ),
                    ),
                  ),

                  const SizedBox(height: 6),

                  // Submit Button
                  ElevatedButton(
                    onPressed: _isLoading ? null : _handleEmailLogin,
                    child: _isLoading
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                          )
                        : const Text('Đăng nhập vào không gian học'),
                  ),

                  const SizedBox(height: 20),

                  // Register link
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Chưa có tài khoản học viên? ',
                        style: TextStyle(fontSize: 13, color: c.textMuted),
                      ),
                      GestureDetector(
                        onTap: () {
                          HapticService.selection();
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const RegisterScreen()),
                          );
                        },
                        child: Text(
                          'Đăng ký ngay',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: c.accentStrong,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 20),

                  // Quick test fill button for reviewers / examiners
                  Center(
                    child: TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: c.textSoft),
                      onPressed: _fillDemoAccount,
                      icon: const Icon(Icons.flash_on_rounded, size: 16),
                      label: const Text(
                        'Điền nhanh tài khoản kiểm thử (Demo)',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
