import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tuber_plus/api.dart';
import 'package:tuber_plus/app_state.dart';
import 'package:tuber_plus/ktv.dart';
import 'package:tuber_plus/local_media.dart';
import 'package:tuber_plus/main.dart';
import 'package:tuber_plus/player/player.dart';
import 'package:tuber_plus/queue.dart';
import 'package:tuber_plus/sync.dart';
import 'package:tuber_plus/up_next.dart';

import 'fakes.dart';

late FakeEngine engine, ytEngine;
bool _fonts = false;
Future<void> loadFonts() async {
  if (_fonts) return;
  _fonts = true;
  final l = FontLoader('Roboto');
  for (final f in ['regular', 'medium', 'bold']) { l.addFont(Future.value(ByteData.sublistView(File('assets/fonts/roboto-$f.ttf').readAsBytesSync()))); }
  await l.load();
}

Future<void> start(WidgetTester t, String route, Size size, {bool login = true}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.reset);
  final store = MemStore();
  if (login) store.m['refresh'] = 'r1';
  api = Api(store: store, base: 'http://t', client: fakeServer());
  engine = FakeEngine();
  ytEngine = FakeEngine();
  player = Player(engine, api, yt: ytEngine);
  queue = PlayQueue();
  sync = SyncQueue();
  local = LocalMedia();
  wire();
  ktv = Ktv();
  upNext = UpNext();
  ytRelated = YouTubeRelated();
  autoNext.value = true;
  await t.runAsync(loadFonts);
  await t.runAsync(api.restore);
  await t.pumpWidget(TuberApp(key: UniqueKey(), initial: route));
  for (var i = 0; i < 8; i++) { await t.pump(const Duration(milliseconds: 50)); }
}

Future<void> finish(WidgetTester t) async {
  await t.runAsync(player.close);
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 11));
}

const sizes = {'mobile 360': Size(360, 740), 'tablet 800': Size(800, 1100), 'desktop 1366': Size(1366, 768), 'siêu rộng 2560': Size(2560, 1200)};
const routes = ['/', '/ktv', '/shorts', '/explore', '/subscriptions', '/history', '/playlists', '/playlist/p1', '/likes', '/uploads', '/library', '/settings', '/search?q=abc', '/notifications', '/upload', '/login', '/channel/c1', '/watch/v1', '/shorts/search?q=abc', '/search?q=abc&k=music', '/now', '/queue', '/music', '/local', '/me', '/devices', '/storage', '/youtube/abc12345678'];

