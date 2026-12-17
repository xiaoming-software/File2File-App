import 'dart:async';

import 'package:file2file/l10n/app_l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/account.dart';
import '../services/auth_controller.dart';
import '../services/portal_api.dart';
import '../theme/app_theme.dart';
import '../utils/user_facing_error.dart';

/// 邮箱验证码注册页。成功后返回 [SavedAccount]（已缓存），由登录页填入 Token。
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _emailCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _submitting = false;
  bool _sendingCode = false;
  bool _success = false;
  int _codeCooldown = 0;
  int _successCountdown = 10;
  String? _error;
  String? _hint;
  SavedAccount? _created;
  Timer? _codeTimer;
  Timer? _successTimer;

  @override
  void dispose() {
    _codeTimer?.cancel();
    _successTimer?.cancel();
    _emailCtrl.dispose();
    _codeCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  void _startCodeCooldown() {
    _codeTimer?.cancel();
    setState(() => _codeCooldown = 60);
    _codeTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_codeCooldown <= 1) {
        timer.cancel();
        setState(() => _codeCooldown = 0);
      } else {
        setState(() => _codeCooldown -= 1);
      }
    });
  }

  void _startSuccessCountdown(SavedAccount created) {
    _successTimer?.cancel();
    setState(() {
      _success = true;
      _created = created;
      _successCountdown = 10;
      _error = null;
      _hint = null;
      _submitting = false;
    });
    _successTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_successCountdown <= 1) {
        timer.cancel();
        _finishToLogin();
      } else {
        setState(() => _successCountdown -= 1);
      }
    });
  }

  void _finishToLogin() {
    _successTimer?.cancel();
    if (!mounted) return;
    Navigator.of(context).pop(_created);
  }

  Future<void> _sendCode() async {
    FocusScope.of(context).unfocus();
    final email = _emailCtrl.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = '请输入有效邮箱'.tr);
      return;
    }
    if (_codeCooldown > 0 || _sendingCode || _submitting) return;

    setState(() {
      _sendingCode = true;
      _error = null;
      _hint = null;
    });
    final auth = context.read<AuthController>();
    try {
      await auth.sendRegisterEmailCode(email);
      if (!mounted) return;
      _startCodeCooldown();
      setState(() {
        _hint = '验证码已发送，请查收邮箱'.tr;
        _sendingCode = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sendingCode = false;
        _error = e is PortalException ? e.message : userFacingError(e);
      });
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final email = _emailCtrl.text.trim();
    final code = _codeCtrl.text.trim();
    final password = _passwordCtrl.text;
    final confirm = _confirmCtrl.text;

    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = '请输入有效邮箱'.tr);
      return;
    }
    if (code.isEmpty) {
      setState(() => _error = '请输入邮箱验证码'.tr);
      return;
    }
    if (password.length < 8 || password.length > 128) {
      setState(() => _error = '密码长度应为 8～128 位'.tr);
      return;
    }
    if (password != confirm) {
      setState(() => _error = '两次输入的密码不一致'.tr);
      return;
    }
    if (_submitting) return;

    setState(() {
      _submitting = true;
      _error = null;
      _hint = null;
    });

    final auth = context.read<AuthController>();
    try {
      final created = await auth.registerWithEmailCode(
        email: email,
        password: password,
        code: code,
      );
      if (!mounted) return;
      if (created == null) {
        setState(() {
          _submitting = false;
          _error = auth.errorMessage ?? '注册失败'.tr;
        });
        return;
      }
      _startSuccessCountdown(created);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = auth.errorMessage ??
            (e is PortalException ? e.message : userFacingError(e));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFFE8F2ED),
                Color(0xFFF5F7F9),
                Color(0xFFE6EEF3),
              ],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 16, 0),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: _submitting
                            ? null
                            : () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.arrow_back_ios_new_rounded),
                        color: AppTheme.ink,
                      ),
                      Expanded(
                        child: Text(
                          _success ? '注册成功'.tr : '注册'.tr,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      return SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(22, 8, 22, 24),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight - 16,
                          ),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 400),
                              child: _success
                                  ? _SuccessCard(
                                      countdown: _successCountdown,
                                      onGoLogin: _finishToLogin,
                                    )
                                  : _RegisterFormCard(
                                      emailCtrl: _emailCtrl,
                                      codeCtrl: _codeCtrl,
                                      passwordCtrl: _passwordCtrl,
                                      confirmCtrl: _confirmCtrl,
                                      obscurePassword: _obscurePassword,
                                      obscureConfirm: _obscureConfirm,
                                      submitting: _submitting,
                                      sendingCode: _sendingCode,
                                      codeCooldown: _codeCooldown,
                                      error: _error,
                                      hint: _hint,
                                      progressMessage:
                                          context.watch<AuthController>().progressMessage,
                                      onTogglePassword: () => setState(
                                        () => _obscurePassword = !_obscurePassword,
                                      ),
                                      onToggleConfirm: () => setState(
                                        () => _obscureConfirm = !_obscureConfirm,
                                      ),
                                      onSendCode: _sendCode,
                                      onSubmit: _submit,
                                      onCancel: () => Navigator.of(context).pop(),
                                    ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SuccessCard extends StatelessWidget {
  const _SuccessCard({
    required this.countdown,
    required this.onGoLogin,
  });

  final int countdown;
  final VoidCallback onGoLogin;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.ink.withValues(alpha: 0.06)),
          boxShadow: [
            BoxShadow(
              color: AppTheme.ink.withValues(alpha: 0.05),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        padding: const EdgeInsets.fromLTRB(22, 28, 22, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: AppTheme.accent.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_rounded,
                color: AppTheme.accent,
                size: 32,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              '注册成功'.tr,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: AppTheme.ink,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Token 已领取并保存。即将返回登录页，请设置认证口令后登录。'.tr,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.45,
                color: AppTheme.ink.withValues(alpha: 0.65),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              AppL10n.current.fill(
                r'$seconds 秒后自动返回登录页',
                {r'$seconds': '$countdown'},
              ),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppTheme.ink.withValues(alpha: 0.45),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: onGoLogin,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                '去登录'.tr,
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RegisterFormCard extends StatelessWidget {
  const _RegisterFormCard({
    required this.emailCtrl,
    required this.codeCtrl,
    required this.passwordCtrl,
    required this.confirmCtrl,
    required this.obscurePassword,
    required this.obscureConfirm,
    required this.submitting,
    required this.sendingCode,
    required this.codeCooldown,
    required this.error,
    required this.hint,
    required this.progressMessage,
    required this.onTogglePassword,
    required this.onToggleConfirm,
    required this.onSendCode,
    required this.onSubmit,
    required this.onCancel,
  });

  final TextEditingController emailCtrl;
  final TextEditingController codeCtrl;
  final TextEditingController passwordCtrl;
  final TextEditingController confirmCtrl;
  final bool obscurePassword;
  final bool obscureConfirm;
  final bool submitting;
  final bool sendingCode;
  final int codeCooldown;
  final String? error;
  final String? hint;
  final String? progressMessage;
  final VoidCallback onTogglePassword;
  final VoidCallback onToggleConfirm;
  final VoidCallback onSendCode;
  final VoidCallback onSubmit;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final codeBusy = sendingCode || codeCooldown > 0 || submitting;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.ink.withValues(alpha: 0.06)),
          boxShadow: [
            BoxShadow(
              color: AppTheme.ink.withValues(alpha: 0.05),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '使用真实邮箱注册 webrpc 账号，领取试用 Token'.tr,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: AppTheme.ink.withValues(alpha: 0.55),
              ),
            ),
            const SizedBox(height: 16),
            _Field(
              label: '邮箱'.tr,
              controller: emailCtrl,
              hint: 'you@example.com',
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              enabled: !submitting,
            ),
            const SizedBox(height: 12),
            _Field(
              label: '邮箱验证码'.tr,
              controller: codeCtrl,
              hint: '6 位数字'.tr,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.next,
              enabled: !submitting,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              suffix: TextButton(
                onPressed: codeBusy ? null : onSendCode,
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.accent,
                  minimumSize: const Size(88, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: sendingCode
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        codeCooldown > 0
                            ? AppL10n.current.fill(
                                r'重新发送（$s秒）',
                                {r'$s': '$codeCooldown'},
                              )
                            : '发送验证码'.tr,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 12),
            _Field(
              label: '密码'.tr,
              controller: passwordCtrl,
              hint: '8～128 位'.tr,
              obscure: obscurePassword,
              textInputAction: TextInputAction.next,
              enabled: !submitting,
              suffix: IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: onTogglePassword,
                icon: Icon(
                  obscurePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 18,
                  color: AppTheme.ink.withValues(alpha: 0.4),
                ),
              ),
            ),
            const SizedBox(height: 12),
            _Field(
              label: '确认密码'.tr,
              controller: confirmCtrl,
              hint: '再次输入密码'.tr,
              obscure: obscureConfirm,
              textInputAction: TextInputAction.done,
              enabled: !submitting,
              onSubmitted: (_) => onSubmit(),
              suffix: IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: onToggleConfirm,
                icon: Icon(
                  obscureConfirm
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 18,
                  color: AppTheme.ink.withValues(alpha: 0.4),
                ),
              ),
            ),
            if (error != null) ...[
              const SizedBox(height: 12),
              Text(
                error!,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFC62828),
                  height: 1.3,
                ),
              ),
            ],
            if (hint != null) ...[
              const SizedBox(height: 10),
              Text(
                hint!,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.accent,
                  height: 1.3,
                ),
              ),
            ],
            if (progressMessage != null && submitting) ...[
              const SizedBox(height: 10),
              Text(
                progressMessage!,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.accent,
                  height: 1.3,
                ),
              ),
            ],
            const SizedBox(height: 18),
            FilledButton(
              onPressed: submitting ? null : onSubmit,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: submitting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      '注册'.tr,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: submitting ? null : onCancel,
              style: TextButton.styleFrom(
                foregroundColor: AppTheme.ink.withValues(alpha: 0.55),
                minimumSize: const Size.fromHeight(40),
              ),
              child: Text(
                '返回登录'.tr,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.controller,
    this.hint,
    this.obscure = false,
    this.suffix,
    this.keyboardType,
    this.textInputAction,
    this.onSubmitted,
    this.enabled = true,
    this.inputFormatters,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final bool obscure;
  final Widget? suffix;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final bool enabled;
  final List<TextInputFormatter>? inputFormatters;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: AppTheme.ink.withValues(alpha: 0.55),
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          obscureText: obscure,
          enabled: enabled,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          onSubmitted: onSubmitted,
          inputFormatters: inputFormatters,
          style: const TextStyle(
            fontSize: 15,
            color: AppTheme.ink,
            fontWeight: FontWeight.w500,
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(
              color: AppTheme.ink.withValues(alpha: 0.28),
              fontWeight: FontWeight.w400,
            ),
            filled: true,
            fillColor: AppTheme.mist.withValues(alpha: 0.55),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            suffixIcon: suffix,
          ),
        ),
      ],
    );
  }
}
