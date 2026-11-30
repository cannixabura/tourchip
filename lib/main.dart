import 'dart:async';
import 'dart:io';

import 'package:app_links/app_links.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:home_widget/home_widget.dart';

import 'aiya/aiya_spots.dart';
import 'aiya/aiya_store.dart';
import 'firebase_options.dart';
import 'l10n.dart';
import 'screens/call_overlay.dart';
import 'screens/group_screen.dart';
import 'screens/home_screen.dart';
import 'screens/intro_screen.dart';
import 'screens/join.dart';
import 'screens/memory_card.dart';
import 'screens/roll_call_screen.dart';
import 'screens/itinerary_screen.dart';
import 'screens/gather_screen.dart';
import 'screens/social.dart';
import 'screens/thanks.dart';
import 'screens/together_screen.dart';
import 'tour/cast.dart';
import 'tour/install_link.dart';
import 'tour/profile.dart';
import 'tour/service.dart';
import 'tour/tour_widget.dart';
import 'tour/zones.dart';
import 'ui/night.dart';

@pragma('vm:entry-point')
Future<void> _onBackgroundMessage(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  final type = message.data['type'];
  // 伺服器的無聲推播：App 還在（在背景）就回一聲，地圖上才不會變灰
  if (type == 'tgroup_ping') await TourService.call('pong');
  // 主畫面小工具：集合、點名、解散（tgroup_wsync）或 12 分鐘沒聯絡（tgroup_ping）時，在背景更新小工具
  if (type == 'tgroup_wsync' || type == 'tgroup_ping') {
    await initZones();
    await initLang();
    await MemoryStore.load();
    if (type == 'tgroup_ping' && !await TourWidget.checkInstalled()) return;
    await TourWidget.backgroundSync(() => TourService.call('status', const {'w': 1}, false));
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(!kDebugMode);
  FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
  PlatformDispatcher.instance.onError = (error, stack) {
    FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    return true;
  };
  FirebaseMessaging.onBackgroundMessage(_onBackgroundMessage);
  await initZones();
  await initLang();
  await ProfileStore.init();
  // 不需要帳號：和城市低語一樣用匿名登入；這支 App 的身分和城市低語各自獨立，彼此不相認
  try {
    if (FirebaseAuth.instance.currentUser == null) await FirebaseAuth.instance.signInAnonymously();
  } catch (_) {}
  PassStore.init();
  AiyaStore.init();
  unawaited(AiyaSpots.load());
  initUnread();
  runApp(const TourChipApp());
}

class TourChipApp extends StatelessWidget {
  const TourChipApp({super.key});

  @override
  Widget build(BuildContext context) {
    // 設定裡換語言：系統元件（日期、按鈕）跟著換；畫面上的 tx() 由 setLang 整個重畫
    return ValueListenableBuilder<String>(valueListenable: appLang, builder: (context, lang, _) => MaterialApp(
      title: tx('旅行團', 'TourChip'),
      locale: appLocale,
      debugShowCheckedModeBanner: false,
      localizationsDelegates: const [GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
      supportedLocales: appLocales,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Night.night900,
        colorScheme: const ColorScheme.dark(primary: Night.auroraViolet, secondary: Night.auroraBlue, surface: Night.night700, error: Night.danger),
        fontFamilyFallback: const ['PingFang TC', 'Noto Sans TC'],
        inputDecorationTheme: InputDecorationTheme(
          filled: true, fillColor: Night.night700,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(Night.radiusSm), borderSide: const BorderSide(color: Night.glassLine)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(Night.radiusSm), borderSide: const BorderSide(color: Night.glassLine)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(Night.radiusSm), borderSide: const BorderSide(color: Night.auroraViolet, width: 2)),
          labelStyle: Night.caption, hintStyle: Night.caption, counterStyle: Night.caption,
        ),
      ),
      home: const RootGate(),
    ));
  }
}

/// 第一層：讀取中 → 不在團裡顯示首頁，在團裡顯示團的地圖。
/// 也負責推播、入團連結、前景收到集合／點名時的全螢幕卡片。
class RootGate extends StatefulWidget {
  const RootGate({super.key});
  @override
  State<RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<RootGate> with WidgetsBindingObserver {
  StreamSubscription<Uri>? _linkSub;
  StreamSubscription<Uri?>? _widgetSub;
  bool _overlayOpen = false;
  bool _introDone = false; // 每次打開 App 都先看導覽（和城市低語一樣），略過或看完才進首頁／團

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    TourService.refresh();
    TourService.createAndroidChannel();
    // 旅程回憶卡：手機上存一份團的摘要（解散後還能做卡片）
    // 不在團裡時伺服器不會再輪詢，所以讀完回憶卡後自己更新一次小工具（剛解散 14 天內顯示回憶卡）
    MemoryStore.load().then((_) {
      if (TourService.loaded.value && TourService.current.value == null) TourWidget.sync(null);
    });
    TourService.current.addListener(_saveMemory);
    TourService.incomingCall.addListener(_onIncomingCall);
    TourService.incomingRoll.addListener(_onIncomingRoll);
    TourService.askThanks.addListener(_onAskThanks);
    TourService.openChat.addListener(_onOpenChat);
    TourService.openTogether.addListener(_onOpenTogether);
    TourService.arrivedNow.addListener(_onArrived);
    PassStore.notice.addListener(_onPassNotice);
    PassStore.load();
    AiyaStore.load();
    _initPush();
    _listenLinks();
    _listenWidget();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    TourService.incomingCall.removeListener(_onIncomingCall);
    TourService.incomingRoll.removeListener(_onIncomingRoll);
    TourService.arrivedNow.removeListener(_onArrived);
    TourService.askThanks.removeListener(_onAskThanks);
    TourService.openChat.removeListener(_onOpenChat);
    TourService.openTogether.removeListener(_onOpenTogether);
    TourService.current.removeListener(_saveMemory);
    PassStore.notice.removeListener(_onPassNotice);
    _linkSub?.cancel();
    _widgetSub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) TourService.resume();
    if (state == AppLifecycleState.paused) TourService.pause();
  }

  Future<void> _initPush() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final messaging = FirebaseMessaging.instance;
    final settings = await messaging.requestPermission(alert: true, badge: true, sound: true);
    // 前景時不顯示系統通知，改由 App 自己跳卡片或提示條
    await messaging.setForegroundNotificationPresentationOptions(alert: false, badge: false, sound: false);
    if (settings.authorizationStatus == AuthorizationStatus.denied) return;
    try {
      if (Platform.isIOS) {
        for (var i = 0; i < 15 && await messaging.getAPNSToken() == null; i++) {
          await Future.delayed(const Duration(milliseconds: 500));
        }
      }
      final token = await messaging.getToken();
      // 推播權杖存在城市低語同一個 Realtime Database 的 tokens/{uid}（伺服器推播都從這裡找）
      if (token != null) await FirebaseDatabase.instance.ref('tokens/$uid').set(token);
      messaging.onTokenRefresh.listen((t) => FirebaseDatabase.instance.ref('tokens/$uid').set(t));
    } catch (_) {}
    // 點了通知打開 App：私訊直接打開那個人的對話
    void opened(RemoteMessage m) {
      TourService.onPush(m.data);
      if ('${m.data['type']}' == 'tgroup_msg' && '${m.data['from'] ?? ''}'.isNotEmpty) TourService.openChat.value = '${m.data['from']}';
      // 最後一天的送花提醒：打開送花面板
      if ('${m.data['type']}' == 'tgroup_thanks') TourService.askThanks.value = true;
      // 投票、揪伴：打開「投票・揪伴」
      if ('${m.data['type']}' == 'tgroup_poll' || '${m.data['type']}' == 'tgroup_jio') TourService.openTogether.value = true;
      // 講解廣播：點了通知就直接開始聽
      if ('${m.data['type']}' == 'tgroup_cast') TourCast.listenFromPush('${m.data['castId'] ?? ''}');
    }
    FirebaseMessaging.onMessageOpenedApp.listen(opened);
    FirebaseMessaging.instance.getInitialMessage().then((m) { if (m != null) opened(m); });
    FirebaseMessaging.onMessage.listen((m) {
      final type = '${m.data['type']}';
      TourService.onPush(m.data);
      // 集合前 15 分鐘的提醒（集合呼叫或行程表）：App 開著時推播不會響，自己響一次並顯示
      if ((type == 'tgroup_call' && '${m.data['pre'] ?? ''}' == '1') || type == 'tgroup_stop') {
        buzz();
        if (m.notification != null && mounted) showGlassToast(context, m.notification!.body ?? '', icon: Icons.alarm);
        return;
      }
      if (type == 'tgroup_call' || type == 'tgroup_roll') return; // 由 _apply 跳出全螢幕卡片
      // 脫隊預警（自己）：震動提醒跟上隊伍
      if (type == 'tgroup_far_self') {
        buzz();
        if (m.notification != null && mounted) showGlassToast(context, m.notification!.body ?? '', icon: Icons.directions_walk, danger: true);
        return;
      }
      if ((type == 'tgroup_lost' || type == 'tgroup_help') && mounted && !_overlayOpen) {
        _overlayOpen = true;
        showLeaderAlert(context, lost: type == 'tgroup_lost').whenComplete(() => _overlayOpen = false);
        return;
      }
      if (m.notification != null && mounted) {
        showGlassToast(context, '${m.notification!.title ?? ''}  ${m.notification!.body ?? ''}', icon: Icons.campaign_outlined);
      }
    });
  }

  /// QR code、分享連結：https://tourchip.web.app/g/<團代碼>?v=<版本>、/v/<團購券>、/d/<草稿代碼>（ChatGPT 開團草稿）
  void _listenLinks() {
    final links = AppLinks();
    void handle(Uri? uri) {
      final link = uri == null ? null : parseTourLink(uri.toString());
      if (link == null || !mounted) return;
      _openLink(link);
    }
    links.getInitialLink().then((uri) async {
      if (uri != null) {
        await markInstallLinkChecked();
        handle(uri);
        return;
      }
      // 新安裝後第一次打開：從入團網頁過來的就自動入團
      final link = await takeInstallLink();
      if (link == null) return;
      for (var i = 0; i < 50 && !TourService.loaded.value; i++) {
        await Future.delayed(const Duration(milliseconds: 300));
      }
      if (!mounted || TourService.current.value != null) return;
      _openLink(link);
    }).catchError((_) {});
    _linkSub = links.uriLinkStream.listen(handle, onError: (_) {});
  }

  /// 開團草稿會打開開團畫面：先略過導覽，開完團回到團的地圖（不是回到導覽）
  Future<void> _openLink(TourLink link) async {
    if (link is DraftLink) {
      if (!_introDone) setState(() => _introDone = true);
      for (var i = 0; i < 30 && !TourService.loaded.value; i++) {
        await Future.delayed(const Duration(milliseconds: 300));
      }
      if (!mounted) return;
    }
    await openTourLink(context, link);
  }

  /// 點了主畫面／鎖定畫面的小工具：tourchip://widget/<目標>
  void _listenWidget() {
    HomeWidget.initiallyLaunchedFromHomeWidget().then(_openWidget).catchError((_) {});
    _widgetSub = HomeWidget.widgetClicked.listen(_openWidget, onError: (_) {});
  }

  Future<void> _openWidget(Uri? uri) async {
    final target = TourWidget.target(uri);
    if (target == null || !mounted) return;
    // 從小工具打開就直接進團（不先看導覽）
    if (!_introDone) setState(() => _introDone = true);
    for (var i = 0; i < 30 && !TourService.loaded.value; i++) {
      await Future.delayed(const Duration(milliseconds: 300));
    }
    if (!mounted) return;
    final nav = Navigator.of(context);
    nav.popUntil((r) => r.isFirst);
    final g = TourService.current.value;
    switch (target) {
      case 'gather' when g?.call != null:
        if (g!.isStaff) {
          await nav.push(MaterialPageRoute(builder: (_) => const RollCallScreen(showCall: true)));
        } else {
          await showCallInfo(context);
        }
      case 'gather' || 'itinerary' when g != null:
        await nav.push(MaterialPageRoute(builder: (_) => const ItineraryScreen()));
      // 控制中心的「我迷路了」：只打開確認畫面，不會直接送出
      case 'lost' when g != null && !g.isStaff:
        await askLost(context, g);
      // 控制中心的「集合」：領隊打開發集合，團員打開集合卡（沒有集合就看行程表）
      case 'call' when g != null && g.isStaff:
        await nav.push(MaterialPageRoute(builder: (_) => const GatherScreen()));
      case 'call' when g?.call != null:
        await showCallInfo(context);
      case 'call' when g != null:
        await nav.push(MaterialPageRoute(builder: (_) => const ItineraryScreen()));
      case 'roll' when g != null:
        await nav.push(MaterialPageRoute(builder: (_) => const RollCallScreen()));
      case 'scan' when g == null:
        await scanAndOpen(context);
      case 'memory' when g == null && MemoryStore.latest.value != null:
        await nav.push(MaterialPageRoute(builder: (_) => MemoryCardScreen(memory: MemoryStore.latest.value!)));
      default:
        break; // map、home：首頁或團的地圖本來就是第一層
    }
  }

  void _onIncomingCall() {
    final call = TourService.incomingCall.value;
    if (call == null || !mounted || _overlayOpen) return;
    TourService.incomingCall.value = null;
    _overlayOpen = true;
    showCallOverlay(context, call).whenComplete(() => _overlayOpen = false);
  }

  void _onIncomingRoll() {
    final rollId = TourService.incomingRoll.value;
    if (rollId == null || !mounted || _overlayOpen) return;
    TourService.incomingRoll.value = null;
    _overlayOpen = true;
    showRollOverlay(context, rollId).whenComplete(() => _overlayOpen = false);
  }

  /// 等團的資料讀進來再打開對話（從通知冷啟動時還沒讀完）
  Future<void> _onOpenChat() async {
    final uid = TourService.openChat.value;
    if (uid == null || !mounted) return;
    for (var i = 0; i < 20 && TourService.current.value == null; i++) {
      await Future.delayed(const Duration(milliseconds: 300));
    }
    TourService.openChat.value = null;
    if (!mounted || TourService.current.value == null) return;
    await openChat(context, uid);
  }

  void _saveMemory() {
    final g = TourService.current.value;
    if (g != null) MemoryStore.save(g);
  }

  /// 點了投票、揪伴的通知：等團的資料讀進來，打開「投票・揪伴」
  Future<void> _onOpenTogether() async {
    if (!TourService.openTogether.value || !mounted) return;
    TourService.openTogether.value = false;
    for (var i = 0; i < 20 && TourService.current.value == null; i++) {
      await Future.delayed(const Duration(milliseconds: 300));
    }
    if (!mounted || TourService.current.value == null) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TogetherScreen()));
  }

  /// 點了最後一天的送花提醒：等團的資料讀進來，打開送花面板
  Future<void> _onAskThanks() async {
    if (!TourService.askThanks.value || !mounted) return;
    TourService.askThanks.value = false;
    await TourService.refresh();
    final g = TourService.current.value;
    if (!mounted || _overlayOpen || g == null || !g.thanksOpen) return;
    await thankFromGroup(context, g);
  }

  /// 到點自動點到了
  void _onArrived() {
    if (!TourService.arrivedNow.value || !mounted) return;
    TourService.arrivedNow.value = false;
    HapticFeedback.mediumImpact();
    showGlassToast(context, tx('到集合點了，已經自動幫你點到', 'You\'re at the meeting point. Checked in automatically.'), icon: Icons.where_to_vote_outlined);
  }

  void _onPassNotice() {
    final msg = PassStore.notice.value;
    if (msg == null || !mounted) return;
    PassStore.notice.value = null;
    showGlassToast(context, msg, icon: Icons.workspace_premium_outlined);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: TourService.loaded,
      builder: (context, loaded, _) => ValueListenableBuilder(
        valueListenable: TourService.current,
        builder: (context, g, _) {
          if (!_introDone) return IntroScreen(onDone: () => setState(() => _introDone = true));
          if (!loaded) return const Scaffold(body: Center(child: CircularProgressIndicator(color: Night.auroraViolet)));
          return g == null ? const HomeScreen() : GroupScreen(key: ValueKey(g.code));
        },
      ),
    );
  }
}
