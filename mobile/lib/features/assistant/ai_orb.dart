import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

enum OrbPhase { idle, listening, speaking, thinking }

class AnimatedAiOrb extends StatefulWidget {
  final OrbPhase phase;
  final VoidCallback onTap;

  const AnimatedAiOrb({
    super.key,
    required this.phase,
    required this.onTap,
  });

  @override
  State<AnimatedAiOrb> createState() => _AnimatedAiOrbState();
}

class _AnimatedAiOrbState extends State<AnimatedAiOrb> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Color primaryColor;
    final Color secondaryColor;
    final IconData icon;

    switch (widget.phase) {
      case OrbPhase.listening:
        primaryColor = AppTheme.roseAccent;
        secondaryColor = const Color(0xFFE11D48);
        icon = Icons.graphic_eq_rounded;
        break;
      case OrbPhase.speaking:
        primaryColor = AppTheme.emeraldAccent;
        secondaryColor = AppTheme.cyanAccent;
        icon = Icons.volume_up_rounded;
        break;
      case OrbPhase.thinking:
        primaryColor = AppTheme.amberAccent;
        secondaryColor = AppTheme.indigoAccent;
        icon = Icons.auto_awesome_rounded;
        break;
      case OrbPhase.idle:
        primaryColor = AppTheme.cyanAccent;
        secondaryColor = AppTheme.indigoAccent;
        icon = Icons.mic_rounded;
        break;
    }

    return GestureDetector(
      onTap: widget.onTap,
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) {
          final t = _ctrl.value;
          final pulse = widget.phase == OrbPhase.idle
              ? 1.0 + 0.03 * math.sin(t * 2 * math.pi)
              : 1.0 + 0.09 * math.sin(t * 4 * math.pi);

          return SizedBox(
            width: 124,
            height: 124,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Outer animated ring
                Transform.scale(
                  scale: 0.92 + 0.25 * t,
                  child: Opacity(
                    opacity: (1.0 - t) * (widget.phase == OrbPhase.idle ? 0.35 : 0.7),
                    child: Container(
                      width: 112,
                      height: 112,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: primaryColor, width: 2),
                      ),
                    ),
                  ),
                ),
                // Inner glowing orb
                Transform.scale(
                  scale: pulse,
                  child: Container(
                    width: 82,
                    height: 82,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [primaryColor, secondaryColor],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: primaryColor.withOpacity(0.45),
                          blurRadius: 26,
                          spreadRadius: 3,
                        ),
                      ],
                    ),
                    child: Icon(icon, color: Colors.white, size: 34),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
