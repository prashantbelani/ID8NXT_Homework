import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'visits.dart';
import 'visit_form.dart';

const ink = Color(0xff142e39);
const teal = Color(0xff00695e);
const mist = Color(0xfff3f6f5);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const FieldLog());
}

class FieldLog extends StatelessWidget {
  const FieldLog({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Field Log',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: teal,
        primary: teal,
        onSurface: ink,
      ),
      scaffoldBackgroundColor: mist,
      appBarTheme: const AppBarTheme(
        backgroundColor: mist,
        foregroundColor: ink,
        centerTitle: false,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(56),
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    home: const Startup(),
  );
}

class Startup extends StatefulWidget {
  const Startup({super.key});
  @override
  State<Startup> createState() => _StartupState();
}

class _StartupState extends State<Startup> {
  late Future<VisitStore> store = VisitStore.open();
  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: store,
    builder: (context, snapshot) {
      if (snapshot.hasData) return Today(logStore: snapshot.requireData);
      return Scaffold(
        body: Center(
          child:
              snapshot.hasError
                  ? TextButton(
                    onPressed: () => setState(() => store = VisitStore.open()),
                    child: const Text(
                      'Could not open visit storage. Tap to retry.',
                    ),
                  )
                  : const CircularProgressIndicator(),
        ),
      );
    },
  );
}

class Today extends StatefulWidget {
  const Today({super.key, required this.logStore});
  final VisitStore logStore;
  @override
  State<Today> createState() => _TodayState();
}

class _TodayState extends State<Today> {
  late final log = VisitLog(widget.logStore);
  late final StreamSubscription<List<ConnectivityResult>> network;
  late final Timer timer;
  late final AppLifecycleListener lifecycle;

  @override
  void initState() {
    super.initState();
    log.refresh();
    log.sync();
    network = Connectivity().onConnectivityChanged.listen(
      (_) => log.sync(),
      onError: (Object error) => log.sync(),
    );
    lifecycle = AppLifecycleListener(onResume: log.sync);
    timer = Timer.periodic(const Duration(seconds: 30), (_) => log.sync());
  }

  @override
  void dispose() {
    network.cancel();
    timer.cancel();
    lifecycle.dispose();
    log.dispose();
    super.dispose();
  }

  Future<void> createVisit() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => VisitForm(onSave: log.add)),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Visit saved on this phone'),
            duration: Duration(seconds: 2),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: log,
    builder: (context, _) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Column(
                children: [
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: log.sync,
                      child: ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
                        itemCount:
                            1 + (log.visits.isEmpty ? 1 : log.visits.length),
                        itemBuilder: (context, i) {
                          if (i == 0) return header(context);
                          if (log.visits.isEmpty) return emptyState();
                          return VisitCard(row: log.visits[i - 1]);
                        },
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
                    child: FilledButton.icon(
                      onPressed: createVisit,
                      icon: const Icon(Icons.add),
                      label: const Text('Log a visit'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget header(BuildContext context) {
    final date = MaterialLocalizations.of(
      context,
    ).formatMediumDate(DateTime.now());
    final status =
        log.busy
            ? 'Checking sync…'
            : log.failed
            ? 'Sync failed · Will retry'
            : log.offline
            ? 'Offline · Saved locally'
            : log.pending > 0
            ? 'Waiting to sync'
            : 'Up to date';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.storefront_rounded, color: teal),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'FIELD LOG',
                style: TextStyle(
                  color: teal,
                  letterSpacing: 1.8,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Text(date),
          ],
        ),
        const SizedBox(height: 22),
        const Text(
          'Today’s visits',
          style: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w800,
            letterSpacing: -1,
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.fromLTRB(18, 16, 10, 8),
          decoration: BoxDecoration(
            color: ink,
            borderRadius: BorderRadius.circular(20),
          ),
          child: DefaultTextStyle(
            style: const TextStyle(color: Colors.white, fontSize: 15),
            child: Column(
              children: [
                Row(
                  children: [
                    metric(log.visits.length, 'Visits today'),
                    metric(log.pending, 'Pending overall'),
                  ],
                ),
                const Divider(color: Colors.white24, height: 24),
                Row(
                  children: [
                    Icon(
                      log.offline
                          ? Icons.cloud_off_outlined
                          : log.failed
                          ? Icons.sync_problem
                          : Icons.cloud_done_outlined,
                      color: const Color(0xff97e7cf),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(status)),
                    IconButton(
                      tooltip: 'Sync now',
                      onPressed: log.busy ? null : log.sync,
                      icon: const Icon(Icons.refresh, color: Colors.white),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        if (log.readError)
          TextButton(
            onPressed: log.refresh,
            child: const Text('Could not load visits. Retry'),
          ),
      ],
    );
  }

  Widget emptyState() {
    return log.readError
        ? const SizedBox.shrink()
        : const Padding(
          padding: EdgeInsets.symmetric(vertical: 48),
          child: Column(
            children: [
              CircleAvatar(
                radius: 36,
                backgroundColor: Color(0xffdcefe9),
                child: Icon(Icons.storefront_rounded, size: 36, color: teal),
              ),
              SizedBox(height: 16),
              Text(
                'No visits yet today',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 6),
              Text(
                'Log your first stop, even when offline.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        );
  }

  Widget metric(int value, String label) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$value',
          style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold),
        ),
        Text(label),
      ],
    ),
  );
}

class VisitCard extends StatelessWidget {
  const VisitCard({super.key, required this.row});
  final RowData row;
  @override
  Widget build(BuildContext context) {
    final synced = row['synced'] == 1;
    final time = DateTime.fromMillisecondsSinceEpoch(row['created'] as int);
    final color = synced ? teal : const Color(0xff8f5100);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (row['photo'] case final File photo) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.file(
                    photo,
                    width: 52,
                    height: 52,
                    fit: BoxFit.cover,
                    cacheWidth: 180,
                    semanticLabel: "Shop front of ${row['shop']}",
                    errorBuilder: (_, error, stack) => const SizedBox.square(
                      dimension: 52,
                      child: Icon(Icons.broken_image_outlined),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Text(
                  row['shop'] as String,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(TimeOfDay.fromDateTime(time).format(context)),
            ],
          ),
          if (row['note'] != '')
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(row['note'] as String),
            ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                row['outcome'] as String,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    synced ? Icons.cloud_done_outlined : Icons.schedule,
                    size: 18,
                    color: color,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    synced ? 'Synced' : 'Pending',
                    style: TextStyle(color: color),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
