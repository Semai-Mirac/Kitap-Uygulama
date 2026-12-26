import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../services/auth_service.dart';

class LoginScreen extends StatefulWidget {
  final Future<void> Function()? onSignIn;
  final VoidCallback? onEnterPreview;

  const LoginScreen({
    super.key,
    this.onSignIn,
    this.onEnterPreview,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _busy = false;

  Future<void> _handleSignIn() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await (widget.onSignIn ?? Auth.signIn)();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Giriş yapılamadı: $e'),
          ),
        );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Widget _buildBookmarkComposition() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Container(
                width: 48,
                height: 0.9,
                color: gold.withValues(alpha: 0.45),
              ),
            ),
            const SizedBox(width: 14),
            Container(
              width: 82,
              height: 82,
              decoration: BoxDecoration(
                color: panel,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: gold.withValues(alpha: 0.65),
                  width: 1.1,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(19),
                child: Image.asset(
                  'assets/branding/app_icon.png',
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.auto_stories_outlined,
                    color: parchment,
                    size: 28,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Flexible(
              child: Container(
                width: 48,
                height: 0.9,
                color: gold.withValues(alpha: 0.45),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Text(
          'KİŞİSEL OKUMA GÜNLÜĞÜ',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: gold.withValues(alpha: 0.9),
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 2.4,
          ),
        ),
      ],
    );
  }

  Widget _buildOrnamentalRule() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: Container(
            width: 36,
            height: 0.8,
            color: gold.withValues(alpha: 0.4),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Icon(
            Icons.auto_awesome,
            size: 13,
            color: gold.withValues(alpha: 0.8),
          ),
        ),
        Flexible(
          child: Container(
            width: 36,
            height: 0.8,
            color: gold.withValues(alpha: 0.4),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - 40).clamp(0.0, double.infinity),
                ),
                child: IntrinsicHeight(
                  child: Column(
                    children: [
                      const Spacer(),
                      _buildBookmarkComposition(),
                      const SizedBox(height: 18),
                      Text(
                        'Bir Kitap\nBir Ben',
                        textAlign: TextAlign.center,
                        style: serif(48).copyWith(height: 1.05),
                      ),
                      const SizedBox(height: 18),
                      _buildOrnamentalRule(),
                      const SizedBox(height: 18),
                      const Text(
                        'Okuduğun her kitap, sende bir iz bırakır.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: muted,
                          fontSize: 14.5,
                          height: 1.45,
                        ),
                      ),
                      const Spacer(),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        height: 54,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: gold,
                            foregroundColor: ink,
                            disabledBackgroundColor: gold.withValues(alpha: 0.5),
                            disabledForegroundColor: ink,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: _busy ? null : _handleSignIn,
                          child: _busy
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: ink,
                                  ),
                                )
                              : const Text(
                                  'Google ile devam et',
                                  style: TextStyle(fontWeight: FontWeight.w600),
                                ),
                        ),
                      ),
                      if (widget.onEnterPreview != null) ...[
                        const SizedBox(height: 8),
                        TextButton.icon(
                          style: TextButton.styleFrom(foregroundColor: gold),
                          onPressed: _busy ? null : widget.onEnterPreview,
                          icon: const Icon(Icons.visibility_outlined, size: 17),
                          label: const Text('Önizleme modunda uygulamayı keşfet'),
                        ),
                      ],
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: panel.withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: muted.withValues(alpha: 0.18),
                          ),
                        ),
                        child: const Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: EdgeInsets.only(top: 1),
                              child: Icon(
                                Icons.lock_outline,
                                size: 15,
                                color: gold,
                              ),
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Notların ve alıntıların varsayılan olarak yalnızca sana özeldir; görünürlüğü dilediğinde kitap bazında değiştirebilirsin.',
                                style: TextStyle(
                                  color: muted,
                                  fontSize: 12,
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
          },
        ),
      ),
    );
  }
}
