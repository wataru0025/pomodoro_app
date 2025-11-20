import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:audioplayers/audioplayers.dart';
import 'dart:convert'; // データを保存・読み込みするために必要

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Advanced Pomodoro',
      theme: ThemeData(
        primarySwatch: Colors.red,
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0; // 選択されているタブの番号

  // タブで表示する画面のリスト
  static const List<Widget> _widgetOptions = <Widget>[
    PomodoroTimerPage(), // 0番: タイマー画面
    StatsPage(),         // 1番: 記録画面
  ];

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _widgetOptions.elementAt(_selectedIndex),
      bottomNavigationBar: BottomNavigationBar(
        items: const <BottomNavigationBarItem>[
          BottomNavigationBarItem(icon: Icon(Icons.timer), label: 'タイマー'),
          BottomNavigationBarItem(icon: Icon(Icons.bar_chart), label: '記録'),
        ],
        currentIndex: _selectedIndex,
        selectedItemColor: Colors.red,
        onTap: _onItemTapped,
      ),
    );
  }
}

// --- タイマー画面 ---
class PomodoroTimerPage extends StatefulWidget {
  const PomodoroTimerPage({super.key});

  @override
  State<PomodoroTimerPage> createState() => _PomodoroTimerPageState();
}

enum TimerStatus { working, shortBreak, longBreak }

class _PomodoroTimerPageState extends State<PomodoroTimerPage> {
  // 設定時間（秒）テスト用に短くしたい場合はここを変更
  static const int workTime = 25 * 60;
  static const int shortBreakTime = 5 * 60;
  static const int longBreakTime = 20 * 60;

  int currentSeconds = workTime;
  Timer? timer;
  bool isRunning = false;
  TimerStatus status = TimerStatus.working;
  int cycleCount = 0; // 何セットやったか

  final player = AudioPlayer(); // 音を鳴らすためのプレイヤー

  // 状態に応じた色を取得
  Color get statusColor {
    switch (status) {
      case TimerStatus.working:
        return Colors.red;
      case TimerStatus.shortBreak:
        return Colors.green;
      case TimerStatus.longBreak:
        return Colors.blue;
    }
  }

  // 状態に応じたメッセージ
  String get statusText {
    switch (status) {
      case TimerStatus.working:
        return '集中モード';
      case TimerStatus.shortBreak:
        return '小休憩';
      case TimerStatus.longBreak:
        return '長休憩';
    }
  }

  String get formattedTime {
    int minutes = currentSeconds ~/ 60;
    int seconds = currentSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  void startTimer() {
    if (timer != null) timer!.cancel();
    setState(() => isRunning = true);

    timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() {
        if (currentSeconds > 0) {
          currentSeconds--;
        } else {
          _onTimerFinished();
        }
      });
    });
  }

  void stopTimer() {
    if (timer != null) timer!.cancel();
    setState(() => isRunning = false);
  }

  void resetTimer() {
    stopTimer();
    setState(() {
      // 現在のモードに合わせて時間を戻す
      switch (status) {
        case TimerStatus.working:
          currentSeconds = workTime;
          break;
        case TimerStatus.shortBreak:
          currentSeconds = shortBreakTime;
          break;
        case TimerStatus.longBreak:
          currentSeconds = longBreakTime;
          break;
      }
    });
  }

  // タイマー終了時の処理
  Future<void> _onTimerFinished() async {
    stopTimer();
    
    // アラームを鳴らす (Web上のフリー音源を使用)
    try {
      await player.play(UrlSource('https://actions.google.com/sounds/v1/alarms/beep_short.ogg'));
    } catch (e) {
      print("音の再生に失敗しました: $e");
    }

    if (status == TimerStatus.working) {
      // 集中モード終了時 -> 記録して休憩へ
      await _saveRecord();
      cycleCount++;
      
      setState(() {
        if (cycleCount % 4 == 0) {
          status = TimerStatus.longBreak;
          currentSeconds = longBreakTime;
        } else {
          status = TimerStatus.shortBreak;
          currentSeconds = shortBreakTime;
        }
      });
    } else {
      // 休憩終了時 -> 集中モードへ
      setState(() {
        status = TimerStatus.working;
        currentSeconds = workTime;
      });
    }
  }

  // 記録を保存する処理
  Future<void> _saveRecord() async {
    final prefs = await SharedPreferences.getInstance();
    // "yyyy-MM-dd" 形式の日付を取得
    String today = DateTime.now().toString().split(' ')[0];
    
    // 保存されているデータを読み込む
    String? recordsJson = prefs.getString('pomodoro_records');
    Map<String, dynamic> records = recordsJson != null ? jsonDecode(recordsJson) : {};

    // 今日の回数を増やす
    int currentCount = records[today] ?? 0;
    records[today] = currentCount + 1;

    // 保存し直す
    await prefs.setString('pomodoro_records', jsonEncode(records));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: statusColor.withOpacity(0.1),
      appBar: AppBar(
        title: Text(statusText),
        backgroundColor: statusColor,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              formattedTime,
              style: TextStyle(fontSize: 80, fontWeight: FontWeight.bold, color: statusColor),
            ),
            const SizedBox(height: 20),
            Text(
              '$cycleCount セット完了',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 40),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ElevatedButton(
                  onPressed: isRunning ? stopTimer : startTimer,
                  style: ElevatedButton.styleFrom(backgroundColor: statusColor, foregroundColor: Colors.white),
                  child: Text(isRunning ? 'STOP' : 'START'),
                ),
                const SizedBox(width: 20),
                OutlinedButton(
                  onPressed: resetTimer,
                  child: const Text('RESET'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// --- 記録画面 ---
class StatsPage extends StatefulWidget {
  const StatsPage({super.key});

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  Map<String, dynamic> records = {};
  int totalCount = 0;

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  Future<void> _loadRecords() async {
    final prefs = await SharedPreferences.getInstance();
    String? recordsJson = prefs.getString('pomodoro_records');
    if (recordsJson != null) {
      setState(() {
        records = jsonDecode(recordsJson);
        // 総回数を計算
        totalCount = records.values.fold(0, (sum, count) => sum + (count as int));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // 日付の新しい順に並び替えるリストを作成
    List<String> sortedKeys = records.keys.toList()..sort((a, b) => b.compareTo(a));

    return Scaffold(
      appBar: AppBar(title: const Text('活動記録')),
      body: Column(
        children: [
          Card(
            margin: const EdgeInsets.all(16),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Column(
                    children: [
                      const Text('総ポモドーロ数', style: TextStyle(fontSize: 16)),
                      Text('$totalCount', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const Divider(),
          Expanded(
            child: ListView.builder(
              itemCount: sortedKeys.length,
              itemBuilder: (context, index) {
                String date = sortedKeys[index];
                int count = records[date];
                return ListTile(
                  leading: const Icon(Icons.check_circle, color: Colors.red),
                  title: Text(date),
                  trailing: Text('$count 回', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                );
              },
            ),
          ),
          ElevatedButton(
             onPressed: () {
               _loadRecords(); // 最新の状態に更新
             }, 
             child: const Text('データを更新')
          )
        ],
      ),
    );
  }
}