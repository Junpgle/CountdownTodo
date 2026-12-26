import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../services/api_service.dart';
import '../services/background_notification_service.dart';
import '../services/desktop_renderer_preference.dart';
import '../services/storage/app_settings_storage.dart';
import '../services/storage/user_session_storage.dart';
import '../storage_service.dart';
import '../utils/app_platform.dart';
import '../widgets/privacy_policy_dialog.dart';
import '../widgets/turnstile_verification_widget.dart';
import 'home_dashboard.dart';
import '../utils/page_transitions.dart';
import '../utils/theme_color_tokens.dart';
import '../widgets/optional_liquid_glass_surface.dart';
import '../utils/app_dialogs.dart';

// ─────────────────────────────────────────────
//  Adaptive color tokens
//  Usage: final t = _T(context);  t.bg / t.primary / …
// ─────────────────────────────────────────────
class _T {
  _T(BuildContext context)
    : _scheme = Theme.of(context).colorScheme,
      _dark = Theme.of(context).brightness == Brightness.dark;

  final ColorScheme _scheme;
  final bool _dark;

  // ── Scaffolding ──
  Color get bg => _scheme.surface;
  Color get surface => _scheme.surface;
  Color get card => _scheme.surfaceContainerLow;

  // ── Borders ──
  Color get border => _scheme.outlineVariant.withValues(alpha: 0.75);
  Color get borderFocus => _scheme.primary.withValues(alpha: 0.62);

  // ── Brand follows global theme ──
  Color get primary => _scheme.primary;
  Color get primaryLt => Color.lerp(_scheme.primary, _scheme.secondary, 0.28)!;
  Color get accent => _scheme.secondary;
  Color get accentLt => Color.lerp(_scheme.secondary, _scheme.tertiary, 0.35)!;
  Color get success => _scheme.cdtSuccess;
  Color get onPrimary => _scheme.onPrimary;

  // ── Text ──
  Color get textPri => _scheme.onSurface;
  Color get textSec => _scheme.onSurfaceVariant;
  Color get textHint => _scheme.onSurfaceVariant.withValues(alpha: 0.68);

  // ── Inputs ──
  Color get inputBg =>
      _scheme.surfaceContainerHighest.withValues(alpha: _dark ? 0.42 : 0.62);
  Color get inputBgF =>
      _scheme.primaryContainer.withValues(alpha: _dark ? 0.30 : 0.46);
  Color get inputBd => _scheme.outlineVariant.withValues(alpha: 0.72);

  // ── Warning / legacy banner ──
  Color get amber => _scheme.cdtWarning;
  Color get amberBg =>
      _scheme.cdtWarningContainer.withValues(alpha: _dark ? 0.22 : 0.45);
  Color get amberBd => _scheme.cdtWarning.withValues(alpha: 0.28);
  Color get amberEm => _scheme.cdtOnWarningContainer;

  // ── Wide-left panel ──
  List<Color> get leftGrad => [primary, Color.lerp(primary, accent, 0.65)!];
  Color get leftText => onPrimary;
  Color get leftTextSec => onPrimary.withValues(alpha: 0.78);
  Color get leftFeatureBg => onPrimary.withValues(alpha: 0.14);
  Color get leftFeatureBd => onPrimary.withValues(alpha: 0.24);

  // ── Tab switcher ──
  Color get tabActiveBg =>
      _scheme.primaryContainer.withValues(alpha: _dark ? 0.42 : 0.76);
  Color get tabActiveBd => primary.withValues(alpha: 0.46);
  Color get tabActiveText => _scheme.onPrimaryContainer;

  // ── Misc ──
  Color get otpBg =>
      _scheme.primaryContainer.withValues(alpha: _dark ? 0.28 : 0.54);
  Color get verifyIconBg =>
      _scheme.primaryContainer.withValues(alpha: _dark ? 0.30 : 0.64);
  Color get verifyIconBd => primary.withValues(alpha: 0.35);
  Color get dropdownBg => card;
}

// ─────────────────────────────────────────────
//  Background orb painter  (repaints on theme switch)
// ─────────────────────────────────────────────
class _OrbPainter extends CustomPainter {
  const _OrbPainter({
    required this.dark,
    required this.primary,
    required this.accent,
  });

  final bool dark;
  final Color primary;
  final Color accent;

  static Size? _cachedSize;
  static bool? _cachedDark;
  static Color? _cachedPrimary;
  static Color? _cachedAccent;
  static final Paint _orb1Paint = Paint();
  static final Paint _orb2Paint = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    final c1 = Offset(size.width * 0.88, size.height * 0.10);
    final c2 = Offset(size.width * 0.08, size.height * 0.80);

    if (_cachedSize != size ||
        _cachedDark != dark ||
        _cachedPrimary != primary ||
        _cachedAccent != accent) {
      final a1 = dark ? 0.20 : 0.10;
      final a2 = dark ? 0.12 : 0.07;
      _orb1Paint.shader = RadialGradient(
        colors: [
          primary.withValues(alpha: a1),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: c1, radius: 240));
      _orb2Paint.shader = RadialGradient(
        colors: [
          accent.withValues(alpha: a2),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: c2, radius: 200));
      _cachedSize = size;
      _cachedDark = dark;
      _cachedPrimary = primary;
      _cachedAccent = accent;
    }

    canvas.drawCircle(c1, 240, _orb1Paint);
    canvas.drawCircle(c2, 200, _orb2Paint);
  }

  @override
  bool shouldRepaint(_OrbPainter old) =>
      old.dark != dark || old.primary != primary || old.accent != accent;
}

// ─────────────────────────────────────────────
//  Reusable labelled text field
// ─────────────────────────────────────────────
class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.label,
    required this.hint,
    required this.icon,
    this.obscure = false,
    this.enabled = true,
    this.keyboardType,
    this.autofillHints,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final IconData icon;
  final bool obscure;
  final bool enabled;
  final TextInputType? keyboardType;
  final Iterable<String>? autofillHints;

  @override
  Widget build(BuildContext context) {
    final t = _T(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.9,
            color: t.textHint,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          obscureText: obscure,
          enabled: enabled,
          keyboardType: keyboardType,
          autofillHints: autofillHints,
          style: TextStyle(
            fontSize: 15,
            color: t.textPri,
            fontWeight: FontWeight.w400,
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: t.textHint, fontSize: 15),
            prefixIcon: Icon(icon, size: 18, color: t.textHint),
            filled: true,
            fillColor: t.inputBg,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: t.inputBd, width: 1),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: t.borderFocus, width: 1.5),
            ),
            disabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: t.border.withValues(alpha: 0.4),
                width: 1,
              ),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 16,
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────
//  Primary gradient button
// ─────────────────────────────────────────────
class _PrimaryBtn extends StatelessWidget {
  const _PrimaryBtn({
    required this.label,
    required this.onPressed,
    this.isAccent = false,
  });
  final String label;
  final VoidCallback onPressed;
  final bool isAccent;

  @override
  Widget build(BuildContext context) {
    final t = _T(context);
    final colors = isAccent ? [t.accent, t.accentLt] : [t.primary, t.primaryLt];
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: colors,
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: colors.first.withValues(alpha: 0.35),
              blurRadius: 18,
              offset: const Offset(0, 7),
            ),
          ],
        ),
        child: ElevatedButton(
          onPressed: onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: t.onPrimary,
              letterSpacing: 0.3,
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  Brand logo
// ─────────────────────────────────────────────
class _BrandLogo extends StatelessWidget {
  const _BrandLogo({this.size = 52});
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = _T(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [t.primary, t.accent],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(size * 0.28),
        boxShadow: [
          BoxShadow(
            color: t.primary.withValues(alpha: 0.38),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Image.asset(
        'assets/icon/app_icon.webp',
        width: size,
        height: size,
        cacheWidth: (size * 3).toInt(),
        cacheHeight: (size * 3).toInt(),
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  Tab switcher  (登录 / 注册)
// ─────────────────────────────────────────────
class _TabSwitcher extends StatelessWidget {
  const _TabSwitcher({required this.isRegister, required this.onToggle});
  final bool isRegister;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final t = _T(context);
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: t.inputBg,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: t.border, width: 1),
      ),
      child: Row(
        children: [
          _tab(context, t, '登录', !isRegister),
          _tab(context, t, '注册', isRegister),
        ],
      ),
    );
  }

  Widget _tab(BuildContext context, _T t, String label, bool active) {
    return Expanded(
      child: GestureDetector(
        onTap: active ? null : onToggle,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeInOut,
          decoration: BoxDecoration(
            color: active ? t.tabActiveBg : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: active ? Border.all(color: t.tabActiveBd, width: 1) : null,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: active ? t.tabActiveText : t.textHint,
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  Server selector
// ─────────────────────────────────────────────
class _ServerSelector extends StatelessWidget {
  const _ServerSelector({required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = _T(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: t.success, shape: BoxShape.circle),
        ),
        const SizedBox(width: 7),
        Text('服务器：', style: TextStyle(fontSize: 12, color: t.textHint)),
        if (kIsWeb)
          Text(
            'Cloudflare 中转（HTTPS）',
            style: TextStyle(
              color: t.textSec,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          )
        else
          DropdownButton<String>(
            value: value,
            underline: const SizedBox(),
            dropdownColor: t.dropdownBg,
            icon: Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 16,
              color: t.textHint,
            ),
            style: TextStyle(
              color: t.primaryLt,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
            items: [
              DropdownMenuItem(
                value: ApiService.serverChoiceCloudflare,
                child: Text(
                  'Cloudflare 中转（HTTPS）',
                  style: TextStyle(color: t.textSec),
                ),
              ),
              DropdownMenuItem(
                value: ApiService.serverChoiceAliyunDirect,
                child: Text('阿里云直连（HTTP）', style: TextStyle(color: t.textSec)),
              ),
            ],
            onChanged: onChanged,
          ),
      ],
    );
  }
}

// ─────────────────────────────────────────────
//  Desktop renderer selector (macOS / Windows)
// ─────────────────────────────────────────────
class _RendererSelector extends StatelessWidget {
  const _RendererSelector({
    required this.value,
    required this.enabled,
    required this.isMacOS,
    required this.onChanged,
  });

  final DesktopFlutterRenderer value;
  final bool enabled;
  final bool isMacOS;
  final ValueChanged<DesktopFlutterRenderer?> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = _T(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.memory_outlined, size: 14, color: t.textHint),
            const SizedBox(width: 6),
            Text('渲染引擎：', style: TextStyle(fontSize: 12, color: t.textHint)),
            DropdownButton<DesktopFlutterRenderer>(
              value: value,
              underline: const SizedBox(),
              dropdownColor: t.dropdownBg,
              icon: Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 16,
                color: t.textHint,
              ),
              style: TextStyle(
                color: t.primaryLt,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
              items: [
                DropdownMenuItem(
                  value: DesktopFlutterRenderer.skia,
                  child: Text(
                    DesktopRendererPreference.labelFor(
                      DesktopFlutterRenderer.skia,
                      isMacOS: isMacOS,
                    ),
                    style: TextStyle(color: t.textSec),
                  ),
                ),
                DropdownMenuItem(
                  value: DesktopFlutterRenderer.impeller,
                  child: Text(
                    DesktopRendererPreference.labelFor(
                      DesktopFlutterRenderer.impeller,
                      isMacOS: isMacOS,
                    ),
                    style: TextStyle(color: t.textSec),
                  ),
                ),
              ],
              onChanged: enabled ? onChanged : null,
            ),
          ],
        ),
        Text(
          '如登录后卡死，可切换渲染引擎并完全退出重启应用',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, color: t.textHint),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────
//  Legacy-data migration banner
// ─────────────────────────────────────────────
class _LegacyBanner extends StatelessWidget {
  const _LegacyBanner({required this.username});
  final String username;

  @override
  Widget build(BuildContext context) {
    final t = _T(context);
    return OptionalLiquidGlassCard(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      borderRadius: 12,
      highContrast: true,
      tint: t.amber.withValues(alpha: 0.16),
      fallbackDecoration: BoxDecoration(
        color: t.amberBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: t.amberBd, width: 1),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 3),
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: t.amber, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: TextStyle(fontSize: 12.5, color: t.amber, height: 1.55),
                children: [
                  const TextSpan(text: '检测到本地存档 '),
                  TextSpan(
                    text: username,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: t.amberEm,
                    ),
                  ),
                  const TextSpan(text: '，注册后将自动迁移数据至云端'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  6-digit OTP input
// ─────────────────────────────────────────────
class _OtpInput extends StatelessWidget {
  const _OtpInput({required this.controller});
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    final t = _T(context);
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      textAlign: TextAlign.center,
      maxLength: 6,
      style: TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.w600,
        color: t.textPri,
        letterSpacing: 12,
      ),
      buildCounter: (
        _, {
        required currentLength,
        required isFocused,
        maxLength,
      }) => null,
      decoration: InputDecoration(
        hintText: '——————',
        hintStyle: TextStyle(
          fontSize: 20,
          color: t.textHint,
          letterSpacing: 10,
        ),
        filled: true,
        fillColor: t.otpBg,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: t.borderFocus, width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: t.primaryLt, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 22,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  Wide-screen left decorative panel
// ─────────────────────────────────────────────
class _WideLeftPanel extends StatelessWidget {
  const _WideLeftPanel();

  @override
  Widget build(BuildContext context) {
    final t = _T(context);
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: t.leftGrad,
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
      ),
      padding: const EdgeInsets.all(48),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _BrandLogo(size: 56),
          const SizedBox(height: 36),
          Text(
            '专注你的\n每一天',
            style: TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w700,
              color: t.leftText,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            '待办、倒计时、番茄钟，\n多端实时同步，让效率触手可及。',
            style: TextStyle(fontSize: 14, color: t.leftTextSec, height: 1.7),
          ),
          const Spacer(),
          ...[
            (Icons.timer_outlined, '番茄钟跨设备实时感知'),
            (Icons.event_outlined, '倒计时 & 重要日提醒'),
            (Icons.cloud_sync_outlined, '增量同步，流量低消耗'),
          ].map(
            (e) => Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: t.leftFeatureBg,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: t.leftFeatureBd, width: 1),
                    ),
                    child: Icon(e.$1, size: 16, color: t.leftText),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    e.$2,
                    style: TextStyle(fontSize: 13.5, color: t.leftTextSec),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  Shared loading spinner
// ─────────────────────────────────────────────
class _Spinner extends StatelessWidget {
  const _Spinner();
  @override
  Widget build(BuildContext context) {
    final t = _T(context);
    return Center(
      child: SizedBox(
        width: 32,
        height: 32,
        child: CircularProgressIndicator(strokeWidth: 2.5, color: t.primaryLt),
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  LoginScreen
// ─────────────────────────────────────────────
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  final _userCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();

  bool _isLoading = false;
  bool _isRegisterMode = false;
  bool _awaitingVerification = false;
  String? _legacyLocalUser;
  String _serverChoice = ApiService.serverChoiceAliyunDirect;
  DesktopFlutterRenderer _desktopRenderer =
      DesktopRendererPreference.defaultRenderer;
  bool _desktopRendererLoaded = false;
  bool _desktopRendererSaving = false;
  bool _privacyAgreed = false;
  int _forgotPasswordStep = 0;
  final _resetEmailCtrl = TextEditingController();
  final _resetCodeCtrl = TextEditingController();
  final _newPassCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();
  final ValueNotifier<int> _resetCodeCooldown = ValueNotifier<int>(0);
  Timer? _cooldownTimer;

  // 🔐 Turnstile 人机验证相关状态
  String? _turnstileToken;
  GlobalKey<State> _turnstileKey = GlobalKey();

  late final AnimationController _contentTransitionController;
  late final Animation<double> _fadeAnim;
  late final Animation<Offset> _slideAnim;

  // ── Lifecycle ────────────────────────────────

  @override
  void initState() {
    super.initState();
    _contentTransitionController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 480),
    );
    _fadeAnim = _contentTransitionController.drive(
      CurveTween(curve: Curves.easeOut),
    );
    _slideAnim = Tween<Offset>(begin: const Offset(0.15, 0.0), end: Offset.zero)
        .animate(
          _contentTransitionController.drive(
            CurveTween(curve: Curves.easeOutCubic),
          ),
        );
    _contentTransitionController.forward();
    _checkLocalLegacyAccount();
    _loadServerChoice();
    _loadDesktopRenderer();
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _resetCodeCooldown.dispose();
    _contentTransitionController.dispose();
    _userCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _codeCtrl.dispose();
    _resetEmailCtrl.dispose();
    _resetCodeCtrl.dispose();
    _newPassCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  // ── Persistence helpers ──────────────────────

  void _loadServerChoice() async {
    final choice = ApiService.normalizeServerChoice(
      await StorageService.getServerChoice(),
    );
    if (mounted) setState(() => _serverChoice = choice);
  }

  void _onServerChoiceChanged(String? val) async {
    if (val == null) return;
    final choice = ApiService.normalizeServerChoice(val);
    setState(() => _serverChoice = choice);
    await StorageService.saveServerChoice(choice);
  }

  Future<void> _loadDesktopRenderer() async {
    if (!DesktopRendererPreference.isSupported) return;
    var renderer = DesktopRendererPreference.defaultRenderer;
    try {
      renderer = await DesktopRendererPreference.load();
    } catch (error) {
      debugPrint('[LoginScreen] Failed to load desktop renderer: $error');
    }
    if (mounted) {
      setState(() {
        _desktopRenderer = renderer;
        _desktopRendererLoaded = true;
      });
    }
  }

  Future<void> _onDesktopRendererChanged(DesktopFlutterRenderer? val) async {
    if (val == null || val == _desktopRenderer) return;
    if (!_desktopRendererLoaded || _desktopRendererSaving) return;

    setState(() => _desktopRendererSaving = true);
    try {
      await DesktopRendererPreference.save(val);
      if (!mounted) return;
      setState(() => _desktopRenderer = val);
      final name = val == DesktopFlutterRenderer.impeller ? 'Impeller' : 'Skia';
      _snack('已切换为 $name，完全退出并重新启动应用后生效');
    } catch (error) {
      if (!mounted) return;
      _snack('保存渲染引擎失败：$error');
    } finally {
      if (mounted) setState(() => _desktopRendererSaving = false);
    }
  }

  void _checkLocalLegacyAccount() async {
    final prefs = await SharedPreferences.getInstance();
    final legacyUser = prefs.getString('login_session');
    if (legacyUser != null && legacyUser.isNotEmpty && mounted) {
      setState(() {
        _legacyLocalUser = legacyUser;
        _userCtrl.text = legacyUser;
        _isRegisterMode = true;
      });
      AppSnackBars.showSnackBar(
        context,
        const SnackBar(content: Text('检测到本地存档，注册后自动同步数据')),
      );
    }
  }

  // ── Data migration ───────────────────────────

  Future<void> _syncLocalDataToCloud(
    int targetUserId,
    String currentUsername,
  ) async {
    final sourceUsername = _legacyLocalUser ?? currentUsername;
    try {
      final prefs = await SharedPreferences.getInstance();
      final deviceId = prefs.getString('app_device_uuid') ?? const Uuid().v4();

      final localScore = prefs.getInt('${sourceUsername}_best_score') ?? 0;
      final localDuration =
          prefs.getInt('${sourceUsername}_best_duration') ?? 0;
      if (localScore > 0) {
        await ApiService.uploadScore(
          userId: targetUserId,
          username: currentUsername,
          score: localScore,
          duration: localDuration > 0 ? localDuration : 60,
        );
      }

      List<Map<String, dynamic>> dirtyTodos = [];
      List<Map<String, dynamic>> dirtyCountdowns = [];

      final todosJson =
          prefs.getString('todos_$sourceUsername') ?? prefs.getString('todos');
      if (todosJson != null) {
        try {
          for (var item in jsonDecode(todosJson) as List) {
            final content = (item['title'] ?? item['content'] ?? '') as String;
            final isDone =
                (item['isDone'] ?? item['isCompleted'] ?? false) as bool;
            if (content.isNotEmpty && !isDone) {
              final nowMs = DateTime.now().millisecondsSinceEpoch;
              dirtyTodos.add({
                'id': const Uuid().v4(),
                'content': content,
                'is_completed': 0,
                'is_deleted': 0,
                'version': 1,
                'updated_at': nowMs,
                'created_at': nowMs,
                'device_id': deviceId,
              });
            }
          }
        } catch (_) {}
      }

      final countdownsJson =
          prefs.getString('countdowns_$sourceUsername') ??
          prefs.getString('countdowns');
      if (countdownsJson != null) {
        try {
          for (var item in jsonDecode(countdownsJson) as List) {
            final title = (item['title'] ?? '') as String;
            final dateStr =
                (item['date'] ?? item['targetTime'] ?? '') as String;
            if (title.isNotEmpty && dateStr.isNotEmpty) {
              final targetTime = DateTime.tryParse(dateStr);
              if (targetTime != null && targetTime.isAfter(DateTime.now())) {
                final nowMs = DateTime.now().millisecondsSinceEpoch;
                dirtyCountdowns.add({
                  'id': const Uuid().v4(),
                  'title': title,
                  'target_time': targetTime.millisecondsSinceEpoch,
                  'is_deleted': 0,
                  'version': 1,
                  'updated_at': nowMs,
                  'created_at': nowMs,
                  'device_id': deviceId,
                });
              }
            }
          }
        } catch (_) {}
      }

      if (dirtyTodos.isNotEmpty || dirtyCountdowns.isNotEmpty) {
        await ApiService.postDeltaSync(
          userId: targetUserId,
          lastSyncTime: 0,
          deviceId: deviceId,
          todosChanges: dirtyTodos,
          countdownsChanges: dirtyCountdowns,
        );
      }
    } catch (e) {
      debugPrint('老数据迁移错误: $e');
    }
  }

  // ── Auth actions ─────────────────────────────

  void _handleLogin() async {
    final email = _emailCtrl.text.trim();
    final pass = _passCtrl.text.trim();
    if (email.isEmpty || pass.isEmpty) {
      _snack('请输入邮箱和密码');
      return;
    }
    if (!_privacyAgreed) {
      _snack('请先阅读并同意隐私政策');
      return;
    }
    if (_turnstileToken == null || _turnstileToken!.isEmpty) {
      _snack('请先完成人机验证');
      return;
    }

    setState(() => _isLoading = true);
    final result = await ApiService.login(
      email,
      pass,
      turnstileToken: _turnstileToken,
    );
    if (!mounted) return;

    if (result['success'] == true) {
      final user = result['user'] as Map<String, dynamic>;
      final token = (result['token'] ?? '') as String;
      await UserSessionStorage.saveLoginSession(
        user['username'] as String,
        token: token,
      );
      unawaited(UserSessionStorage.syncCurrentDeviceRegistration());
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('current_user_id', user['id'] as int);
      await BackgroundNotificationService.configureNotificationPoll(
        userId: user['id'] as int,
        token: token,
        apiBaseUrl: ApiService.effectiveBaseUrl,
      );
      if (_legacyLocalUser != null) {
        await _syncLocalDataToCloud(
          user['id'] as int,
          user['username'] as String,
        );
      }
      TextInput.finishAutofillContext(shouldSave: true);
      _finalizeLoginAndNavigate(user['username'] as String);
    } else {
      setState(() => _isLoading = false);
      // 🔐 登录失败时重置 Turnstile，因为 token 只能用一次
      _resetTurnstile();
      _snack('登录失败：${result['message']}');
    }
  }

  void _handleRegister() async {
    if (!_awaitingVerification) {
      if (_userCtrl.text.trim().isEmpty ||
          _emailCtrl.text.trim().isEmpty ||
          _passCtrl.text.trim().isEmpty) {
        _snack('请填写完整注册信息');
        return;
      }
      // 🔐 首次注册（获取验证码）时需要 Turnstile 验证
      if (_turnstileToken == null || _turnstileToken!.isEmpty) {
        _snack('请先完成人机验证');
        return;
      }
    } else {
      if (_codeCtrl.text.trim().isEmpty) {
        _snack('请输入邮箱收到的验证码');
        return;
      }
    }
    if (!_privacyAgreed) {
      _snack('请先阅读并同意隐私政策');
      return;
    }

    setState(() => _isLoading = true);
    final regResult = await ApiService.register(
      _userCtrl.text.trim(),
      _emailCtrl.text.trim(),
      _passCtrl.text.trim(),
      code: _awaitingVerification ? _codeCtrl.text.trim() : null,
      turnstileToken: _turnstileToken,
    );
    if (!mounted) return;
    setState(() => _isLoading = false);

    if (regResult['success'] == true) {
      if (regResult['require_verify'] == true) {
        setState(() => _awaitingVerification = true);
        _snack('验证码已发送至邮箱，请查收并输入');
      } else {
        _performAutoLoginAfterRegister(
          _emailCtrl.text.trim(),
          _passCtrl.text.trim(),
          _userCtrl.text.trim(),
        );
      }
    } else {
      // 🔐 注册失败时重置 Turnstile
      _resetTurnstile();
      _snack(regResult['message'] ?? '操作失败');
    }
  }

  void _performAutoLoginAfterRegister(
    String email,
    String pass,
    String username,
  ) async {
    await AppSettingsStorage.setPrivacyPolicyAgreed(true);
    if (!mounted) return;
    setState(() => _isLoading = true);
    final loginResult = await ApiService.login(email, pass);
    if (!mounted) return;

    if (loginResult['success'] == true) {
      final userInfo = loginResult['user'] as Map<String, dynamic>;
      final token = (loginResult['token'] ?? '') as String;
      _snack('注册成功，正在同步数据…');
      await UserSessionStorage.saveLoginSession(username, token: token);
      unawaited(UserSessionStorage.syncCurrentDeviceRegistration());
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('current_user_id', userInfo['id'] as int);
      await BackgroundNotificationService.configureNotificationPoll(
        userId: userInfo['id'] as int,
        token: token,
        apiBaseUrl: ApiService.effectiveBaseUrl,
      );
      await _syncLocalDataToCloud(userInfo['id'] as int, username);
      TextInput.finishAutofillContext(shouldSave: true);
      _finalizeLoginAndNavigate(username);
    } else {
      setState(() {
        _isLoading = false;
        _awaitingVerification = false;
        _isRegisterMode = false;
      });
      _snack('注册成功，请手动登录');
    }
  }

  void _finalizeLoginAndNavigate(String username) {
    if (!mounted) return;
    if (_privacyAgreed) {
      AppSettingsStorage.setPrivacyPolicyAgreed(true);
    }
    setState(() => _isLoading = false);
    Navigator.pushReplacement(
      context,
      PageTransitions.fadeThrough(HomeDashboard(username: username)),
    );
  }

  void _toggleMode() {
    TextInput.finishAutofillContext(shouldSave: false);
    _contentTransitionController
      ..reset()
      ..forward();
    setState(() {
      _isRegisterMode = !_isRegisterMode;
      _awaitingVerification = false;
      _codeCtrl.clear();
      _turnstileToken = null;
    });
    // 切换模式时重置 Turnstile
    _resetTurnstile();
  }

  /// 🔐 重置 Turnstile 验证状态
  void _resetTurnstile() {
    setState(() {
      _turnstileToken = null;
      // 通过更换 key 强制重建 widget 来实现重置
      _turnstileKey = GlobalKey();
    });
  }

  void _snack(String msg) {
    if (!mounted) return;
    AppSnackBars.showSnackBar(context, SnackBar(content: Text(msg)));
  }

  void _showPrivacyDialog(BuildContext context) {
    showAppDialog(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => PrivacyPolicyDialog(
        isUpdate: false,
        onAgree: () {
          Navigator.pop(dialogContext);
          setState(() => _privacyAgreed = true);
        },
        onDisagree: () {
          Navigator.pop(dialogContext);
          setState(() => _privacyAgreed = false);
        },
      ),
    );
  }

  void _openForgotPassword() {
    TextInput.finishAutofillContext(shouldSave: false);
    _resetEmailCtrl.text = _emailCtrl.text.trim();
    _resetCodeCtrl.clear();
    _newPassCtrl.clear();
    _confirmPassCtrl.clear();
    setState(() => _forgotPasswordStep = 1);
  }

  void _handleSendResetCode() async {
    if (_resetCodeCooldown.value > 0) return;
    final email = _resetEmailCtrl.text.trim();
    if (email.isEmpty) {
      _snack('请输入邮箱地址');
      return;
    }
    setState(() {
      _isLoading = true;
      _resetCodeCooldown.value = 60;
    });
    final result = await ApiService.forgotPassword(email);
    if (!mounted) return;
    setState(() => _isLoading = false);
    if (result['success'] == true) {
      TextInput.finishAutofillContext(shouldSave: true);
      _snack(result['message']);
      setState(() => _forgotPasswordStep = 2);
      _cooldownTimer?.cancel();
      _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (_resetCodeCooldown.value <= 0) {
          timer.cancel();
          return;
        }
        _resetCodeCooldown.value--;
      });
    } else {
      _snack(result['message']);
      _resetCodeCooldown.value = 0;
    }
  }

  void _handleResetPassword() async {
    final email = _resetEmailCtrl.text.trim();
    final code = _resetCodeCtrl.text.trim();
    final newPass = _newPassCtrl.text;
    final confirmPass = _confirmPassCtrl.text;

    if (code.isEmpty) {
      _snack('请输入验证码');
      return;
    }
    if (newPass.isEmpty || confirmPass.isEmpty) {
      _snack('请输入新密码并确认');
      return;
    }
    if (newPass.length < 6) {
      _snack('密码长度不能少于 6 位');
      return;
    }
    if (newPass != confirmPass) {
      _snack('两次输入的密码不一致');
      return;
    }

    setState(() => _isLoading = true);
    final result = await ApiService.resetPassword(email, code, newPass);
    if (!mounted) return;
    setState(() => _isLoading = false);
    if (result['success'] == true) {
      _snack(result['message']);
      setState(() {
        _forgotPasswordStep = 0;
        _emailCtrl.text = email;
      });
    } else {
      _snack(result['message']);
    }
  }

  // ── Build ────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final t = _T(context);
    return Scaffold(
      backgroundColor: t.bg,
      body: Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _OrbPainter(
                  dark: t._dark,
                  primary: t.primary,
                  accent: t.accent,
                ),
              ),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (ctx, constraints) {
                return constraints.maxWidth >= 768
                    ? _buildWideLayout()
                    : _buildNarrowLayout();
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWideLayout() {
    return Row(
      children: [
        const Expanded(child: _WideLeftPanel()),
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 56, vertical: 40),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: _wrapEntranceTransition(_buildFormContent()),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNarrowLayout() {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(24, 16, 24, 32 + bottomInset),
        child: _wrapEntranceTransition(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _BrandLogo(size: 44),
              const SizedBox(height: 20),
              _buildFormContent(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _wrapEntranceTransition(Widget child) {
    return AnimatedBuilder(
      animation: _contentTransitionController,
      child: child,
      builder: (context, child) {
        if (_contentTransitionController.value >= 0.999) {
          return child!;
        }
        return SlideTransition(
          position: _slideAnim,
          child: FadeTransition(opacity: _fadeAnim, child: child),
        );
      },
    );
  }

  Widget _buildFormContent() {
    final Widget child;
    if (_forgotPasswordStep > 0) {
      child = _buildForgotPasswordView();
    } else if (_awaitingVerification) {
      child = _buildVerifyView();
    } else {
      child = _buildMainForm();
    }
    return AutofillGroup(
      onDisposeAction: AutofillContextAction.cancel,
      child: child,
    );
  }

  // ── Main form ────────────────────────────────

  Widget _buildMainForm() {
    final t = _T(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _isRegisterMode ? '账号升级' : '欢迎回来',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: t.textPri,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          _isRegisterMode ? '注册云账号，解锁多端同步' : '登录以同步你的全部数据',
          style: TextStyle(fontSize: 13, color: t.textSec),
        ),
        const SizedBox(height: 20),
        if (_legacyLocalUser != null && _isRegisterMode) ...[
          _LegacyBanner(username: _legacyLocalUser!),
          const SizedBox(height: 16),
        ],
        _TabSwitcher(isRegister: _isRegisterMode, onToggle: _toggleMode),
        const SizedBox(height: 16),
        if (_isRegisterMode) ...[
          _Field(
            controller: _userCtrl,
            label: '用户名',
            hint: '设置你的用户名',
            icon: Icons.person_outline_rounded,
            autofillHints: const [AutofillHints.newUsername],
          ),
          const SizedBox(height: 16),
        ],
        _Field(
          controller: _emailCtrl,
          label: '邮箱',
          hint: '输入邮箱地址',
          icon: Icons.mail_outline_rounded,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
        ),
        const SizedBox(height: 16),
        _Field(
          controller: _passCtrl,
          label: '密码',
          hint: _isRegisterMode ? '设置密码' : '输入密码',
          icon: Icons.lock_outline_rounded,
          obscure: true,
          autofillHints: _isRegisterMode
              ? const [AutofillHints.newPassword]
              : const [AutofillHints.password],
        ),
        if (!_isRegisterMode)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _openForgotPassword,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                '忘记密码？',
                style: TextStyle(
                  fontSize: 12.5,
                  color: t.primaryLt,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        const SizedBox(height: 20),
        Row(
          children: [
            Checkbox(
              value: _privacyAgreed,
              onChanged: (val) => setState(() => _privacyAgreed = val ?? false),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
              ),
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            Expanded(
              child: GestureDetector(
                onTap: () => _showPrivacyDialog(context),
                child: RichText(
                  text: TextSpan(
                    style: TextStyle(
                      fontSize: 12.5,
                      color: t.textSec,
                      height: 1.4,
                    ),
                    children: [
                      const TextSpan(text: '我已阅读并同意'),
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: TextButton(
                          onPressed: () => _showPrivacyDialog(context),
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            '《隐私政策》',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: t.primaryLt,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        // 🔐 Cloudflare Turnstile 人机验证
        _buildTurnstileSection(),
        const SizedBox(height: 12),
        if (_isLoading)
          const _Spinner()
        else
          _PrimaryBtn(
            label: _isRegisterMode ? '获取验证码' : '登录',
            onPressed: _isRegisterMode ? _handleRegister : _handleLogin,
            isAccent: _isRegisterMode,
          ),
        const SizedBox(height: 28),
        _ServerSelector(
          value: _serverChoice,
          onChanged: _onServerChoiceChanged,
        ),
        if (DesktopRendererPreference.isSupported) ...[
          const SizedBox(height: 4),
          _RendererSelector(
            value: _desktopRenderer,
            enabled: _desktopRendererLoaded && !_desktopRendererSaving,
            isMacOS: AppPlatform.isMacOS,
            onChanged: _onDesktopRendererChanged,
          ),
        ],
      ],
    );
  }

  // ── Verify view (6-digit OTP) ────────────────

  Widget _buildVerifyView() {
    final t = _T(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: t.verifyIconBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: t.verifyIconBd, width: 1),
          ),
          child: Icon(
            Icons.mark_email_read_outlined,
            color: t.primaryLt,
            size: 26,
          ),
        ),
        const SizedBox(height: 20),
        Text(
          '验证邮箱',
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w700,
            color: t.textPri,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '验证码已发送至你的邮箱，\n请在下方输入 6 位验证码',
          style: TextStyle(fontSize: 14, color: t.textSec, height: 1.6),
        ),
        const SizedBox(height: 32),
        _OtpInput(controller: _codeCtrl),
        const SizedBox(height: 28),
        if (_isLoading)
          const _Spinner()
        else
          _PrimaryBtn(label: '验证并完成注册', onPressed: _handleRegister),
        const SizedBox(height: 18),
        Center(
          child: TextButton(
            onPressed: () => setState(() => _awaitingVerification = false),
            child: Text(
              '← 返回修改邮箱',
              style: TextStyle(
                fontSize: 13,
                color: t.primaryLt,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ── Forgot password view ───────────────

  Widget _buildForgotPasswordView() {
    final t = _T(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: t.verifyIconBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: t.verifyIconBd, width: 1),
          ),
          child: Icon(Icons.lock_reset_outlined, color: t.primaryLt, size: 26),
        ),
        const SizedBox(height: 20),
        Text(
          '重置密码',
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w700,
            color: t.textPri,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _forgotPasswordStep == 1
              ? '输入注册时使用的邮箱，\n我们将发送验证码到你的邮箱'
              : '输入验证码并设置新密码',
          style: TextStyle(fontSize: 14, color: t.textSec, height: 1.6),
        ),
        const SizedBox(height: 28),
        if (_forgotPasswordStep == 1) ...[
          _Field(
            controller: _resetEmailCtrl,
            label: '邮箱',
            hint: '输入注册邮箱',
            icon: Icons.mail_outline_rounded,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
          ),
          const SizedBox(height: 28),
          if (_isLoading)
            const _Spinner()
          else
            ValueListenableBuilder<int>(
              valueListenable: _resetCodeCooldown,
              builder: (context, cooldown, child) {
                if (cooldown > 0) {
                  return SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: t.textHint.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Center(
                        child: Text(
                          '$cooldown 秒后可重新发送',
                          style: TextStyle(
                            fontSize: 14,
                            color: t.textHint,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  );
                }
                return _PrimaryBtn(
                  label: '发送验证码',
                  onPressed: _handleSendResetCode,
                );
              },
            ),
        ] else ...[
          _Field(
            controller: _resetEmailCtrl,
            label: '邮箱',
            hint: '注册邮箱',
            icon: Icons.mail_outline_rounded,
            keyboardType: TextInputType.emailAddress,
            enabled: false,
          ),
          const SizedBox(height: 16),
          _OtpInput(controller: _resetCodeCtrl),
          const SizedBox(height: 16),
          _Field(
            controller: _newPassCtrl,
            label: '新密码',
            hint: '设置新密码（至少6位）',
            icon: Icons.lock_outline_rounded,
            obscure: true,
            autofillHints: const [AutofillHints.newPassword],
          ),
          const SizedBox(height: 16),
          _Field(
            controller: _confirmPassCtrl,
            label: '确认密码',
            hint: '再次输入新密码',
            icon: Icons.lock_outline_rounded,
            obscure: true,
            autofillHints: const [AutofillHints.newPassword],
          ),
          const SizedBox(height: 28),
          if (_isLoading)
            const _Spinner()
          else
            _PrimaryBtn(
              label: '重置密码',
              onPressed: _handleResetPassword,
              isAccent: true,
            ),
        ],
        const SizedBox(height: 18),
        Center(
          child: TextButton(
            onPressed: () => setState(() => _forgotPasswordStep = 0),
            child: Text(
              '← 返回登录',
              style: TextStyle(
                fontSize: 13,
                color: t.primaryLt,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ── Turnstile 验证区域 ────────────────────

  Widget _buildTurnstileSection() {
    final t = _T(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '人机验证'.toUpperCase(),
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.9,
            color: t.textHint,
          ),
        ),
        const SizedBox(height: 8),
        TurnstileVerificationWidget(
          key: _turnstileKey,
          isDarkMode: t._dark,
          disabled: _isLoading,
          // 登录页 130，注册页 150
          height: _isRegisterMode ? 150 : 130,
          // 🔐 登录/注册使用不同 action，后端会校验
          action: _isRegisterMode ? 'register' : 'login',
          onVerified: (token) {
            setState(() {
              _turnstileToken = token;
            });
          },
          onExpired: () {
            setState(() {
              _turnstileToken = null;
            });
            _snack('验证已过期，请重新验证');
          },
          onError: (message) {
            setState(() {
              _turnstileToken = null;
            });
          },
        ),
      ],
    );
  }
}
