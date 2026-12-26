import 'package:flutter/material.dart';
import '../state/vanet_controller.dart';
import '../theme/vanet_theme.dart';
import 'login_screen.dart';
import 'map_screen.dart';
import 'notifications_screen.dart';
import 'profile_screen.dart';
import 'roads_security_screen.dart';

class VanetShell extends StatefulWidget {
  const VanetShell({super.key, required this.controller});

  final VanetController controller;

  @override
  State<VanetShell> createState() => _VanetShellState();
}

class _VanetShellState extends State<VanetShell> with WidgetsBindingObserver {
  int _currentTab = 0;
  bool _wasLoggedIn = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    widget.controller.onAppLifecycleChanged(state);
  }

  void _setTab(int index) {
    setState(() => _currentTab = index);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        if (widget.controller.isCheckingSession) {
          return Scaffold(
            backgroundColor: VanetColors.background,
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Image.asset(
                      'assets/images/app_logo.png',
                      width: 84,
                      height: 84,
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'VANET LiveTrack',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: VanetColors.navyBar,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                ],
              ),
            ),
          );
        }

        if (!widget.controller.isLoggedIn) {
          _wasLoggedIn = false;
          _currentTab = 0;
          return LoginScreen(controller: widget.controller);
        }

        if (!_wasLoggedIn) {
          _wasLoggedIn = true;
          _currentTab = 0;
        }

        final unread = widget.controller.unreadAlertCount;
        final pendingPeers = widget.controller.pendingIncomingCount;

        return Scaffold(
          body: IndexedStack(
            index: _currentTab,
            children: [
              MapScreen(
                controller: widget.controller,
                onOpenAlertsTab: () => _setTab(2),
                onOpenConnectTab: () => _setTab(1),
                onNavigateTab: _setTab,
              ),
              RoadsSecurityScreen(
                controller: widget.controller,
                onOpenMap: () => _setTab(0),
                onOpenAlerts: () => _setTab(2),
              ),
              NotificationsScreen(
                controller: widget.controller,
                onSelectTab: _setTab,
              ),
              ProfileScreen(controller: widget.controller),
            ],
          ),
          bottomNavigationBar: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              border: const Border(
                top: BorderSide(color: Color(0xFFE5EAF2), width: 1),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: NavigationBarTheme(
              data: NavigationBarThemeData(
                backgroundColor: Colors.white,
                indicatorColor: const Color(0xFFE8F1FE),
                indicatorShape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                height: 64,
                labelTextStyle: WidgetStateProperty.resolveWith((states) {
                  final selected = states.contains(WidgetState.selected);
                  return TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected
                        ? VanetColors.primaryBlue
                        : VanetColors.textMuted,
                  );
                }),
                iconTheme: WidgetStateProperty.resolveWith((states) {
                  final selected = states.contains(WidgetState.selected);
                  return IconThemeData(
                    size: 22,
                    color: selected
                        ? VanetColors.primaryBlue
                        : VanetColors.textMuted,
                  );
                }),
              ),
              child: NavigationBar(
                selectedIndex: _currentTab,
                onDestinationSelected: _setTab,
                elevation: 0,
                destinations: [
                  const NavigationDestination(
                    icon: Icon(Icons.map_outlined),
                    selectedIcon: Icon(Icons.map_rounded),
                    label: 'Map',
                  ),
                  NavigationDestination(
                    icon: Badge(
                      isLabelVisible: pendingPeers > 0,
                      label: Text('$pendingPeers'),
                      child: const Icon(Icons.alt_route_outlined),
                    ),
                    selectedIcon: Badge(
                      isLabelVisible: pendingPeers > 0,
                      label: Text('$pendingPeers'),
                      child: const Icon(Icons.alt_route_rounded),
                    ),
                    label: 'Roads',
                  ),
                  NavigationDestination(
                    icon: Badge(
                      isLabelVisible: unread > 0,
                      label: Text('$unread'),
                      child: const Icon(Icons.notifications_none_rounded),
                    ),
                    selectedIcon: Badge(
                      isLabelVisible: unread > 0,
                      label: Text('$unread'),
                      child: const Icon(Icons.notifications_rounded),
                    ),
                    label: 'Alerts',
                  ),
                  const NavigationDestination(
                    icon: Icon(Icons.settings_outlined),
                    selectedIcon: Icon(Icons.settings_rounded),
                    label: 'Settings',
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
