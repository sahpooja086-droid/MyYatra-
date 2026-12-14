import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../theme/showcase_theme.dart';
import '../../widgets/showcase_widgets.dart';
import '../../widgets/myyatra_logo.dart';
import '../auth/auth_widgets.dart';
import 'admin_widgets.dart';

class AdminAuthorizationScreen extends StatelessWidget {
  const AdminAuthorizationScreen({
    super.key,
    required this.title,
    required this.message,
    required this.icon,
    this.loading = false,
    this.granted = false,
    this.actionLabel,
    this.onAction,
    this.onSignOut,
  });

  final String title;
  final String message;
  final IconData icon;
  final bool loading;
  final bool granted;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) => ShowcaseTheme(
    child: Scaffold(
      backgroundColor: AppColors.cream,
      appBar: adminAppBar('Admin Authorization'),
      body: AdminPaper(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpace.section),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: CircleAvatar(
                      radius: 34,
                      backgroundColor: granted
                          ? AppColors.green
                          : AppColors.rose,
                      child: Icon(icon, color: AppColors.deepMaroon, size: 32),
                    ),
                  ),
                  const SizedBox(height: AppSpace.section),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      title,
                      style: adminHeading(29),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: AppSpace.compact),
                  Text(message, textAlign: TextAlign.center),
                  if (granted) ...[
                    const SizedBox(height: AppSpace.section),
                    const ShowcaseCard(
                      padding: EdgeInsets.zero,
                      child: ListTile(
                        leading: Icon(
                          Icons.verified_user_outlined,
                          color: AppColors.maroon,
                        ),
                        title: Text('Role: Administrator'),
                        subtitle: Text('District and place management'),
                      ),
                    ),
                  ],
                  if (loading) ...[
                    const SizedBox(height: AppSpace.section),
                    const Center(child: CircularProgressIndicator()),
                  ],
                  const SizedBox(height: AppSpace.section),
                  const AdminLandscape(),
                  if (actionLabel != null && onAction != null) ...[
                    const SizedBox(height: AppSpace.section),
                    ElevatedButton(
                      style: AppTheme.primaryButton,
                      onPressed: onAction,
                      child: Text(actionLabel!, textAlign: TextAlign.center),
                    ),
                  ],
                  if (onSignOut != null)
                    TextButton(
                      onPressed: onSignOut,
                      child: const Text('Sign out'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class AdminLoginScreen extends StatefulWidget {
  const AdminLoginScreen({
    super.key,
    required this.signIn,
    required this.onBack,
  });

  final Future<void> Function(String email, String password) signIn;
  final VoidCallback onBack;

  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.signIn(_email.text.trim(), _password.text);
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = switch (error.code) {
          'network-request-failed' => 'Check your connection and try again.',
          'too-many-requests' =>
            'Too many attempts. Wait a moment and try again.',
          _ => 'Could not sign in. Check your credentials and try again.',
        };
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not sign in. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && !_busy) widget.onBack();
    },
    child: ShowcaseTheme(
      child: Scaffold(
        backgroundColor: AppColors.cream,
        appBar: adminAppBar('Admin Sign-in'),
        body: AdminPaper(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpace.section),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(
                        child: MyYatraLogo(size: MyYatraLogoSize.medium),
                      ),
                      const SizedBox(height: AppSpace.section),
                      TextFormField(
                        controller: _email,
                        enabled: !_busy,
                        decoration: const InputDecoration(
                          labelText: 'Admin email',
                          prefixIcon: Icon(Icons.mail_outline),
                        ),
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.email],
                        validator: (value) => isValidEmail(value?.trim() ?? '')
                            ? null
                            : 'Enter a valid email address',
                      ),
                      const SizedBox(height: AppSpace.gap),
                      TextFormField(
                        controller: _password,
                        enabled: !_busy,
                        obscureText: _obscure,
                        autofillHints: const [AutofillHints.password],
                        decoration: InputDecoration(
                          labelText: 'Password',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            tooltip: _obscure
                                ? 'Show password'
                                : 'Hide password',
                            onPressed: () =>
                                setState(() => _obscure = !_obscure),
                            icon: Icon(
                              _obscure
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                        onFieldSubmitted: (_) => _submit(),
                        validator: (value) => value == null || value.isEmpty
                            ? 'Enter your password'
                            : null,
                      ),
                      if (_error case final error?) ...[
                        const SizedBox(height: AppSpace.gap),
                        AuthErrorBanner(message: error),
                      ],
                      const SizedBox(height: AppSpace.section),
                      ElevatedButton(
                        style: AppTheme.primaryButton,
                        onPressed: _busy ? null : _submit,
                        child: _busy
                            ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text(
                                'Sign in as administrator',
                                textAlign: TextAlign.center,
                              ),
                      ),
                      TextButton(
                        onPressed: _busy ? null : widget.onBack,
                        child: const Text('Back to user login'),
                      ),
                      const SizedBox(height: AppSpace.gap),
                      const AdminLandscape(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
