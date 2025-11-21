import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:audioplayers/audioplayers.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ultimate Study App',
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
  int _selectedIndex = 0;

  static const List<Widget> _widgetOptions = <Widget>[
    PomodoroTimerPage(),
    TodoPage(), // 新しく追加！
    StatsPage(),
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
          BottomNavigationBarItem(icon: Icon(Icons.check_box), label: 'ToDo'), // アイコン変更
          BottomNavigationBarItem(icon: Icon(Icons.bar_chart), label: '記録'),
        ],
        currentIndex: _selectedIndex,
        selectedItemColor: Colors.red,
        onTap: _onItemTapped,
      ),
    );
  }
}

// ==========================================
// 1. タイマー画面 (前回と同じ)
// ==========================================
class PomodoroTimerPage extends StatefulWidget {
  const PomodoroTimerPage({super.key});

  @override
  State<PomodoroTimerPage> createState() => _PomodoroTimerPageState();
}

enum TimerStatus { working, shortBreak, longBreak }

class _PomodoroTimerPageState extends State<PomodoroTimerPage> {
  static const int workTime = 25 * 60;
  static const int shortBreakTime = 5 * 60;
  static const int longBreakTime = 20 * 60;

  int currentSeconds = workTime;
  Timer? timer;
  bool isRunning = false;
  TimerStatus status = TimerStatus.working;
  int cycleCount = 0;
  final player = AudioPlayer();

  Color get statusColor {
    switch (status) {
      case TimerStatus.working: return Colors.red;
      case TimerStatus.shortBreak: return Colors.green;
      case TimerStatus.longBreak: return Colors.blue;
    }
  }

  String get statusText {
    switch (status) {
      case TimerStatus.working: return '集中モード';
      case TimerStatus.shortBreak: return '小休憩';
      case TimerStatus.longBreak: return '長休憩';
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
      switch (status) {
        case TimerStatus.working: currentSeconds = workTime; break;
        case TimerStatus.shortBreak: currentSeconds = shortBreakTime; break;
        case TimerStatus.longBreak: currentSeconds = longBreakTime; break;
      }
    });
  }

  Future<void> _onTimerFinished() async {
    stopTimer();
    try {
      await player.play(UrlSource('https://actions.google.com/sounds/v1/alarms/beep_short.ogg'));
    } catch (e) {
      debugPrint("Audio Error: $e");
    }

    if (status == TimerStatus.working) {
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
      setState(() {
        status = TimerStatus.working;
        currentSeconds = workTime;
      });
    }
  }

  Future<void> _saveRecord() async {
    final prefs = await SharedPreferences.getInstance();
    String today = DateTime.now().toString().split(' ')[0];
    String? recordsJson = prefs.getString('pomodoro_records');
    Map<String, dynamic> records = recordsJson != null ? jsonDecode(recordsJson) : {};
    int currentCount = records[today] ?? 0;
    records[today] = currentCount + 1;
    await prefs.setString('pomodoro_records', jsonEncode(records));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: statusColor.withOpacity(0.1),
      appBar: AppBar(title: Text(statusText), backgroundColor: statusColor, foregroundColor: Colors.white),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(formattedTime, style: TextStyle(fontSize: 80, fontWeight: FontWeight.bold, color: statusColor)),
            const SizedBox(height: 20),
            Text('$cycleCount セット完了', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 40),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ElevatedButton(onPressed: isRunning ? stopTimer : startTimer, style: ElevatedButton.styleFrom(backgroundColor: statusColor, foregroundColor: Colors.white), child: Text(isRunning ? 'STOP' : 'START')),
                const SizedBox(width: 20),
                OutlinedButton(onPressed: resetTimer, child: const Text('RESET')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ==========================================
// 2. ToDo画面 (今回新規作成)
// ==========================================
class TodoPage extends StatefulWidget {
  const TodoPage({super.key});

  @override
  State<TodoPage> createState() => _TodoPageState();
}

class _TodoPageState extends State<TodoPage> {
  DateTime selectedDate = DateTime.now();
  List<Map<String, dynamic>> todos = [];
  final TextEditingController _taskController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadTodos();
  }

  String get dateKey => selectedDate.toString().split(' ')[0];

  // タスクとルーティン設定を読み込む
  Future<void> _loadTodos() async {
    final prefs = await SharedPreferences.getInstance();
    
    // 1. この日付のルーティンが生成済みかチェック
    List<String> generatedDates = prefs.getStringList('generated_dates') ?? [];
    if (!generatedDates.contains(dateKey)) {
      await _generateRecurringTasks(prefs);
      generatedDates.add(dateKey);
      await prefs.setStringList('generated_dates', generatedDates);
    }

    // 2. 保存されているタスクを読み込む
    String? todosJson = prefs.getString('todos_$dateKey');
    if (todosJson != null) {
      setState(() {
        todos = List<Map<String, dynamic>>.from(jsonDecode(todosJson));
      });
    } else {
      setState(() {
        todos = [];
      });
    }
  }

  // ルーティン設定に基づいてタスクを自動生成
  Future<void> _generateRecurringTasks(SharedPreferences prefs) async {
    String? rulesJson = prefs.getString('recurring_rules');
    if (rulesJson == null) return;

    List<dynamic> rules = jsonDecode(rulesJson);
    List<Map<String, dynamic>> newTasks = [];

    // 今日の曜日にマッチするルールを探す (月=1, ... 日=7)
    int weekday = selectedDate.weekday; 

    for (var rule in rules) {
      List<dynamic> days = rule['days']; // [1, 3, 5] など
      if (days.contains(weekday)) {
        newTasks.add({
          'title': rule['title'],
          'isDone': false,
        });
      }
    }

    if (newTasks.isNotEmpty) {
      // 既存のタスクがあればマージする（念のため）
      String? existingJson = prefs.getString('todos_$dateKey');
      List<dynamic> currentList = existingJson != null ? jsonDecode(existingJson) : [];
      currentList.addAll(newTasks);
      await prefs.setString('todos_$dateKey', jsonEncode(currentList));
    }
  }

  Future<void> _addTodo(String title) async {
    setState(() {
      todos.add({'title': title, 'isDone': false});
    });
    _saveTodos();
    _taskController.clear();
  }

  Future<void> _toggleTodo(int index) async {
    setState(() {
      todos[index]['isDone'] = !todos[index]['isDone'];
    });
    _saveTodos();
  }

  Future<void> _deleteTodo(int index) async {
    setState(() {
      todos.removeAt(index);
    });
    _saveTodos();
  }

  Future<void> _saveTodos() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('todos_$dateKey', jsonEncode(todos));
  }

  void _changeDate(int days) {
    setState(() {
      selectedDate = selectedDate.add(Duration(days: days));
    });
    _loadTodos();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => _changeDate(-1)),
            Text(dateKey, style: const TextStyle(fontSize: 18)),
            IconButton(icon: const Icon(Icons.arrow_forward), onPressed: () => _changeDate(1)),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const RecurringSettingsPage()),
            ).then((_) => _loadTodos()), // 戻ってきたら再読み込み
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: todos.isEmpty
                ? const Center(child: Text("タスクがありません"))
                : ListView.builder(
                    itemCount: todos.length,
                    itemBuilder: (context, index) {
                      final todo = todos[index];
                      return ListTile(
                        leading: Checkbox(
                          value: todo['isDone'],
                          onChanged: (_) => _toggleTodo(index),
                        ),
                        title: Text(
                          todo['title'],
                          style: TextStyle(
                            decoration: todo['isDone'] ? TextDecoration.lineThrough : null,
                            color: todo['isDone'] ? Colors.grey : Colors.black,
                          ),
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete, color: Colors.grey),
                          onPressed: () => _deleteTodo(index),
                        ),
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _taskController,
                    decoration: const InputDecoration(
                      hintText: '新しいタスクを入力',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                ElevatedButton(
                  onPressed: () {
                    if (_taskController.text.isNotEmpty) {
                      _addTodo(_taskController.text);
                    }
                  },
                  child: const Text('追加'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ==========================================
// 3. ルーティン設定画面 (今回新規作成)
// ==========================================
class RecurringSettingsPage extends StatefulWidget {
  const RecurringSettingsPage({super.key});

  @override
  State<RecurringSettingsPage> createState() => _RecurringSettingsPageState();
}

class _RecurringSettingsPageState extends State<RecurringSettingsPage> {
  List<Map<String, dynamic>> rules = [];
  final TextEditingController _ruleController = TextEditingController();
  
  // 曜日選択用 (0:月, ... 6:日) ※DartのDateTime.weekdayは1~7なので注意して扱う
  List<bool> selectedDays = List.generate(7, (_) => true); 
  final List<String> weekLabels = ["月", "火", "水", "木", "金", "土", "日"];

  @override
  void initState() {
    super.initState();
    _loadRules();
  }

  Future<void> _loadRules() async {
    final prefs = await SharedPreferences.getInstance();
    String? rulesJson = prefs.getString('recurring_rules');
    if (rulesJson != null) {
      setState(() {
        rules = List<Map<String, dynamic>>.from(jsonDecode(rulesJson));
      });
    }
  }

  Future<void> _addRule() async {
    if (_ruleController.text.isEmpty) return;

    // 選択された曜日を数値リストに変換 (月=1, ... 日=7)
    List<int> days = [];
    for (int i = 0; i < 7; i++) {
      if (selectedDays[i]) days.add(i + 1);
    }

    setState(() {
      rules.add({
        'title': _ruleController.text,
        'days': days,
      });
      _ruleController.clear();
    });
    _saveRules();
  }

  Future<void> _deleteRule(int index) async {
    setState(() {
      rules.removeAt(index);
    });
    _saveRules();
  }

  Future<void> _saveRules() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('recurring_rules', jsonEncode(rules));
  }

  String _daysToString(List<dynamic> days) {
    if (days.length == 7) return "毎日";
    return days.map((d) => weekLabels[d - 1]).join(", ");
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("自動追加設定")),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                TextField(
                  controller: _ruleController,
                  decoration: const InputDecoration(labelText: '自動追加するタスク名'),
                ),
                const SizedBox(height: 10),
                const Text("追加する曜日:"),
                ToggleButtons(
                  isSelected: selectedDays,
                  onPressed: (int index) {
                    setState(() {
                      selectedDays[index] = !selectedDays[index];
                    });
                  },
                  children: weekLabels.map((l) => Text(l)).toList(),
                ),
                const SizedBox(height: 10),
                ElevatedButton(onPressed: _addRule, child: const Text("ルールを追加")),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: ListView.builder(
              itemCount: rules.length,
              itemBuilder: (context, index) {
                final rule = rules[index];
                return ListTile(
                  title: Text(rule['title']),
                  subtitle: Text(_daysToString(rule['days'])),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete, color: Colors.red),
                    onPressed: () => _deleteRule(index),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ==========================================
// 4. 記録画面 (前回と同じ)
// ==========================================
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
        totalCount = records.values.fold(0, (sum, count) => sum + (count as int));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    List<String> sortedKeys = records.keys.toList()..sort((a, b) => b.compareTo(a));
    return Scaffold(
      appBar: AppBar(title: const Text('活動記録')),
      body: Column(
        children: [
          Card(
            margin: const EdgeInsets.all(16),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  const Text('総ポモドーロ数', style: TextStyle(fontSize: 16)),
                  Text('$totalCount', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          ),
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
          ElevatedButton(onPressed: _loadRecords, child: const Text('データを更新')),
        ],
      ),
    );
  }
}