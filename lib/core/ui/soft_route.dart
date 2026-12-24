import 'package:flutter/material.dart';

/// Плавный переход между экранами Portals ENG.
///
/// Входящий экран появляется с небольшим смещением
/// и увеличением масштаба.
///
/// При отключении системных анимаций переход
/// отображается без визуальных эффектов.
class SoftRoute<T> extends PageRouteBuilder<T> {
  SoftRoute({
    required WidgetBuilder builder,
    RouteSettings? settings,
    bool fullscreenDialog = false,
    Duration duration = const Duration(milliseconds: 320),
    Duration reverseDuration = const Duration(milliseconds: 240),
  }) : super(
          settings: settings,
          fullscreenDialog: fullscreenDialog,
          transitionDuration: duration,
          reverseTransitionDuration: reverseDuration,
          pageBuilder: (
            BuildContext context,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
          ) {
            return builder(context);
          },
          transitionsBuilder: (
            BuildContext context,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
            Widget child,
          ) {
            if (MediaQuery.maybeOf(context)?.disableAnimations == true) {
              return child;
            }
            final Animation<double> curved =
                animation.drive(CurveTween(curve: Curves.easeOutCubic));
            final Animation<Offset> position =
                curved.drive(Tween<Offset>(
              begin: const Offset(0.035, 0.025),
              end: Offset.zero,
            ));
            final Animation<double> scale =
                curved.drive(Tween<double>(begin: 0.975, end: 1));
            return FadeTransition(
              opacity: curved,
              child: SlideTransition(
                position: position,
                child: ScaleTransition(
                  scale: scale,
                  child: child,
                ),
              ),
            );
          },
        );
}

/// Вспомогательные методы навигации.
///
/// Пример:
/// context.openSoft(const SomeScreen());
extension PortalsNavigation on BuildContext {
  Future<T?> openSoft<T>(
    Widget screen, {
    String? routeName,
  }) {
    return Navigator.of(this).push<T>(
      SoftRoute<T>(
        settings: RouteSettings(name: routeName),
        builder: (_) => screen,
      ),
    );
  }

  Future<T?> replaceSoft<T, TO>(
    Widget screen, {
    TO? result,
    String? routeName,
  }) {
    return Navigator.of(this).pushReplacement<T, TO>(
      SoftRoute<T>(
        settings: RouteSettings(name: routeName),
        builder: (_) => screen,
      ),
      result: result,
    );
  }

  Future<T?> resetSoft<T>(
    Widget screen, {
    String? routeName,
  }) {
    return Navigator.of(this).pushAndRemoveUntil<T>(
      SoftRoute<T>(
        settings: RouteSettings(name: routeName),
        builder: (_) => screen,
      ),
      (_) => false,
    );
  }
}
