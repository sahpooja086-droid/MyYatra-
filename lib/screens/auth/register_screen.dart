import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../theme/app_theme.dart';

import 'auth_page.dart';
import 'auth_widgets.dart';

const Color maroon = AppColors.maroon;
const Color purple = AppColors.purple;

Future<void> showPrivacyPolicy(BuildContext context) async {
  await showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(
        'Privacy Policy & Terms',
        style: TextStyle(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.bold,
        ),
      ),
      content: const SingleChildScrollView(
        child: Text(
          'MyYatra Privacy Policy\n\n'
          'By creating an account, you agree that MyYatra '
          'may collect and store your name and email address '
          'to provide its services.\n\n'
          'Your information will be used for account management '
          'and improving your experience.\n\n'
          'Please review the official privacy policy before '
          'using the application.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            'Close',
            style: TextStyle(color: Theme.of(context).colorScheme.primary),
          ),
        ),
      ],
    ),
  );
}

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, this.auth, this.onRegistrationComplete});

  final FirebaseAuth? auth;
  final VoidCallback? onRegistrationComplete;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _isLoading = false;
  bool _policyAccepted = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (!_policyAccepted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please accept the Privacy Policy & Terms.'),
          backgroundColor: AppColors.errorText,
        ),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final auth = widget.auth ?? FirebaseAuth.instance;
      final firestore = FirebaseFirestore.instanceFor(app: auth.app);
      final credential = await auth.createUserWithEmailAndPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
      );

      final user = credential.user;

      if (user == null) {
        throw Exception('Unable to create user account.');
      }

      await user.updateDisplayName(_nameController.text.trim());

      await firestore.collection('users').doc(user.uid).set({
        'uid': user.uid,
        'fullName': _nameController.text.trim(),
        'displayName': _nameController.text.trim(),
        'email': _emailController.text.trim(),
        'policyAccepted': true,
        'policyVersion': '1.0',
        'policyAcceptedAt': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
      });

      // The callback is kept independent of this route's lifetime because
      // AuthGate may replace the registration route as soon as Auth changes.
      widget.onRegistrationComplete?.call();

      // AuthGate may already be closing this route after account creation.
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Account created successfully!'),
          backgroundColor: Colors.green,
        ),
      );

      Navigator.pop(context);
    } on FirebaseAuthException catch (e) {
      String message;

      switch (e.code) {
        case 'email-already-in-use':
          message = 'This email is already registered.';
          break;
        case 'weak-password':
          message = 'Password is too weak.';
          break;
        case 'invalid-email':
          message = 'Please enter a valid email address.';
          break;
        default:
          message = e.message ?? 'Registration failed.';
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), backgroundColor: AppColors.errorText),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Registration failed: $e'),
          backgroundColor: AppColors.errorText,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    bool isPassword = false,
    bool obscureText = false,
    VoidCallback? toggleVisibility,
    TextInputType keyboardType = TextInputType.text,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      textInputAction: controller == _confirmPasswordController
          ? TextInputAction.done
          : TextInputAction.next,
      autofillHints: [
        isPassword
            ? AutofillHints.newPassword
            : controller == _nameController
            ? AutofillHints.name
            : AutofillHints.email,
      ],
      validator: validator,
      decoration: authFormDecoration(
        label: label,
        icon: icon,
        suffixIcon: isPassword
            ? IconButton(
                tooltip: obscureText
                    ? 'Show ${label.toLowerCase()}'
                    : 'Hide ${label.toLowerCase()}',
                icon: Icon(
                  obscureText
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                onPressed: toggleVisibility,
              )
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      heading: 'Begin Your Yatra.',
      subtitle: 'Every great journey begins with a single step.',
      compact: true,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildTextField(
              controller: _nameController,
              label: 'Full Name',
              icon: Icons.person_outline,
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Please enter your full name';
                }
                return null;
              },
            ),

            const SizedBox(height: 16),

            _buildTextField(
              controller: _emailController,
              label: 'Email Address',
              icon: Icons.email_outlined,
              keyboardType: TextInputType.emailAddress,
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Please enter your email';
                }
                if (!RegExp(r'^[^@]+@[^@]+\.[^@]+').hasMatch(value.trim())) {
                  return 'Please enter a valid email';
                }
                return null;
              },
            ),

            const SizedBox(height: 16),

            _buildTextField(
              controller: _passwordController,
              label: 'Password',
              icon: Icons.lock_outline,
              isPassword: true,
              obscureText: _obscurePassword,
              toggleVisibility: () {
                setState(() {
                  _obscurePassword = !_obscurePassword;
                });
              },
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Please enter a password';
                }
                if (value.length < 6) {
                  return 'Password must be at least 6 characters';
                }
                return null;
              },
            ),

            const SizedBox(height: 16),

            _buildTextField(
              controller: _confirmPasswordController,
              label: 'Confirm Password',
              icon: Icons.lock_outline,
              isPassword: true,
              obscureText: _obscureConfirmPassword,
              toggleVisibility: () {
                setState(() {
                  _obscureConfirmPassword = !_obscureConfirmPassword;
                });
              },
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Please confirm your password';
                }
                if (value != _passwordController.text) {
                  return 'Passwords do not match';
                }
                return null;
              },
            ),

            const SizedBox(height: 12),

            Row(
              children: [
                Checkbox(
                  value: _policyAccepted,
                  activeColor: Theme.of(context).colorScheme.primary,
                  semanticLabel: 'Accept Privacy Policy & Terms',
                  onChanged: (value) =>
                      setState(() => _policyAccepted = value ?? false),
                ),
                Expanded(
                  child: AuthSwitchLink(
                    prompt: 'I agree to the',
                    label: 'Privacy Policy & Terms',
                    onPressed: () => showPrivacyPolicy(context),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            AuthPrimaryButton(
              label: 'Create My Account',
              isLoading: _isLoading,
              onPressed: _register,
              trailingIcon: Icons.arrow_forward,
            ),
            const SizedBox(height: 8),
            AuthSwitchLink(
              prompt: 'Already an explorer?',
              label: 'Sign in',
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
  }
}
