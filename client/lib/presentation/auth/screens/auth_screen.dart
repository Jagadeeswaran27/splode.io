import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:client/core/config/env_config.dart';
import 'package:client/core/theme/splode_colors.dart';
import 'package:client/core/theme/splode_text_styles.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/core/providers/audio_provider.dart';
import 'package:client/presentation/core/utils/responsive_layout.dart';
import 'package:client/presentation/core/utils/splode_snackbar.dart';
import 'package:client/presentation/core/widgets/auth_button.dart';
import 'package:client/presentation/core/widgets/responsive_content_container.dart';

/// Maps raw auth and network exceptions to concise user-facing copy.
String friendlyAuthError(Object error) {
  final raw = error is AuthException ? error.message : error.toString();
  final lower = raw.toLowerCase();
  if (error is SocketException ||
      error is TimeoutException ||
      error is AuthRetryableFetchException ||
      lower.contains('socketexception') ||
      lower.contains('clientexception') ||
      lower.contains('network is unreachable') ||
      lower.contains('failed host lookup') ||
      lower.contains('connection refused') ||
      lower.contains('connection reset') ||
      lower.contains('connection closed') ||
      lower.contains('software caused connection abort')) {
    return 'No internet connection. Please check your network and try again.';
  }

  if (error is AuthException) {
    if (error.statusCode == '500' ||
        error.message.contains('Database error saving new user')) {
      return 'Could not finish creating your account. Please try again.';
    }
    final msg = error.message.trim();
    if (msg.isNotEmpty && !msg.startsWith('{')) {
      return msg;
    }
    return 'Authentication failed. Please try again.';
  }
  return 'Sign-in failed. Please try again.';
}

/// The login/signup screen supporting Google Sign-In and anonymous Guest play.
///
/// Uses a warm charcoal + amber aesthetic.
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  String? _loadingAction;
  static const _bgDark = SplodeColors.background;
  static const _amber = SplodeColors.gold;
  static const _amberLight = SplodeColors.goldLight;
  static const _cream = SplodeColors.cream;

  String _friendlyAuthError(Object error) => friendlyAuthError(error);

  @override
  void initState() {
    super.initState();
    // Start background music when the app launches and reaches this screen
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(audioProvider).playMenuMusic();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgDark,
      body: Stack(
        children: [
          // Warm ambient glow — top-left
          Positioned(
            top: -120,
            left: -80,
            child: Container(
              width: 320,
              height: 320,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    _amber.withValues(alpha: 0.12),
                    _amber.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
          // Warm ambient glow — bottom-right
          Positioned(
            bottom: -140,
            right: -60,
            child: Container(
              width: 360,
              height: 360,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    _amber.withValues(alpha: 0.08),
                    _amber.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),

          // Main content
          SafeArea(
            child: Stack(
              children: [
                Center(
                  child: SingleChildScrollView(
                    child: ResponsiveContentContainer(
                      maxWidth: SplodeBreakpoints.maxFormWidth,
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(height: context.isShortScreen ? 20.0 : 50.0),

                          // Logo mark — a simple decorative accent
                          Container(
                            width: context.isShortScreen ? 48.0 : 64.0,
                            height: context.isShortScreen ? 48.0 : 64.0,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: _amber.withValues(alpha: 0.4),
                                width: 2,
                              ),
                            ),
                            child: Center(
                              child: Container(
                                width: context.isShortScreen ? 18.0 : 24.0,
                                height: context.isShortScreen ? 18.0 : 24.0,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: _amber.withValues(alpha: 0.6),
                                ),
                              ),
                            ),
                          ),
                          SizedBox(height: context.isShortScreen ? 16.0 : 28.0),

                          // Title
                          Text(
                            'SPLODE.IO',
                            style: SplodeTextStyles.outfit(
                              fontSize: context.isShortScreen ? 34.0 : 44.0,
                              fontWeight: FontWeight.w700,
                              color: _cream,
                              height: 1.1,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'CHAIN REACTION ARENA',
                            style: SplodeTextStyles.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 4,
                              color: _amberLight.withValues(alpha: 0.6),
                            ),
                          ),

                          SizedBox(height: context.isShortScreen ? 24.0 : 48.0),

                          // Divider line
                          Container(
                            width: 40,
                            height: 1.5,
                            color: _amber.withValues(alpha: 0.3),
                          ),

                          SizedBox(height: context.isShortScreen ? 24.0 : 40.0),

                          // Auth Buttons
                          Column(
                            children: [
                              AuthButton(
                                text: 'Play as Guest',
                                icon: const Icon(Icons.person_outline_rounded),
                                style: AuthButtonStyle.primary,
                                isLoading: _loadingAction == 'guest',
                                onPressed: () async {
                                  if (_loadingAction != null) return;
                                  setState(() => _loadingAction = 'guest');
                                  try {
                                    await ref
                                        .read(authLogicProvider)
                                        .signInAnonymously();
                                  } catch (e) {
                                    if (context.mounted) {
                                      setState(() => _loadingAction = null);
                                      SplodeSnackbar.show(
                                        context: context,
                                        message: _friendlyAuthError(e),
                                        type: SnackbarType.error,
                                      );
                                    }
                                  }
                                },
                              ),
                              SizedBox(
                                height: context.isShortScreen ? 20.0 : 28.0,
                              ),
                              Row(
                                children: [
                                  Expanded(
                                    child: Container(
                                      height: 1,
                                      color: _amber.withValues(alpha: 0.2),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                    ),
                                    child: Text(
                                      'OR CONTINUE WITH',
                                      style: SplodeTextStyles.inter(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: 1.5,
                                        color: _amberLight.withValues(
                                          alpha: 0.5,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: Container(
                                      height: 1,
                                      color: _amber.withValues(alpha: 0.2),
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(
                                height: context.isShortScreen ? 20.0 : 28.0,
                              ),
                              Row(
                                children: [
                                  Expanded(
                                    child: AuthButton(
                                      text: 'Google',
                                      icon: Image.asset(
                                        'assets/icons/google.png',
                                        width: 20,
                                        height: 20,
                                      ),
                                      style: AuthButtonStyle.secondary,
                                      isLoading: _loadingAction == 'google',
                                      onPressed: () async {
                                        if (_loadingAction != null) return;
                                        setState(
                                          () => _loadingAction = 'google',
                                        );
                                        try {
                                          await ref
                                              .read(authLogicProvider)
                                              .signInWithGoogle(
                                                webClientId:
                                                    EnvConfig.googleWebClientId,
                                              );
                                        } catch (e) {
                                          if (context.mounted) {
                                            setState(
                                              () => _loadingAction = null,
                                            );
                                            SplodeSnackbar.show(
                                              context: context,
                                              message: _friendlyAuthError(e),
                                              type: SnackbarType.error,
                                            );
                                          }
                                        }
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: AuthButton(
                                      text: 'Email',
                                      icon: const Icon(Icons.email_outlined),
                                      style: AuthButtonStyle.outline,
                                      onPressed: () {
                                        if (_loadingAction != null) return;
                                        SplodeSnackbar.show(
                                          context: context,
                                          message: 'Email login coming soon!',
                                          type: SnackbarType.info,
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),

                          SizedBox(height: context.isShortScreen ? 20.0 : 36.0),

                          // Footer
                          Text(
                            'By continuing, you agree to our',
                            style: SplodeTextStyles.inter(
                              fontSize: 11,
                              color: Colors.white.withValues(alpha: 0.3),
                            ),
                          ),
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                GestureDetector(
                                  onTap: () {},
                                  child: Text(
                                    'Terms of Service',
                                    style: SplodeTextStyles.inter(
                                      fontSize: 11,
                                      color: _amberLight.withValues(alpha: 0.5),
                                      decoration: TextDecoration.underline,
                                      decorationColor: _amberLight.withValues(
                                        alpha: 0.3,
                                      ),
                                    ),
                                  ),
                                ),
                                Text(
                                  '  &  ',
                                  style: SplodeTextStyles.inter(
                                    fontSize: 11,
                                    color: Colors.white.withValues(alpha: 0.2),
                                  ),
                                ),
                                GestureDetector(
                                  onTap: () {},
                                  child: Text(
                                    'Privacy Policy',
                                    style: SplodeTextStyles.inter(
                                      fontSize: 11,
                                      color: _amberLight.withValues(alpha: 0.5),
                                      decoration: TextDecoration.underline,
                                      decorationColor: _amberLight.withValues(
                                        alpha: 0.3,
                                      ),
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
                ),

                // Mute Button
                Positioned(
                  top: 16,
                  right: 16,
                  child: Consumer(
                    builder: (context, ref, child) {
                      final isMuted = ref.watch(audioMutedProvider);
                      return IconButton(
                        icon: Icon(
                          isMuted
                              ? Icons.volume_off_rounded
                              : Icons.volume_up_rounded,
                          color: Colors.white.withValues(alpha: 0.7),
                        ),
                        onPressed: () {
                          ref.read(audioProvider).toggleMute();
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
