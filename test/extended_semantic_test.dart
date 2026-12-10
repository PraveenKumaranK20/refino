import 'dart:convert';

import 'package:refino/refino.dart';
import 'package:test/test.dart';

import 'semantic_engine_test.dart' as fixture;
import 'refino_test.dart' as base;

const limit = Timeout(Duration(minutes: 3));
Future<SemanticScan> scan(
  String code, {
  bool flutter = false,
  String? policy,
}) async {
  final root = fixture.configured(flutter: flutter);
  base.put(root, 'lib/a.dart', code);
  if (policy != null) base.put(root, 'refino.yaml', policy);
  final result = await fixture.resolved(root);
  expect(result.extended['extendedStatus'], 'partial', reason: result.detail);
  return result;
}

const flutterImport = "import 'package:flutter/widgets.dart'; ";
void main() {
  test('branch-specific cleanup produces lifecycle gap candidate', () async {
    final r = await scan(
      '${flutterImport}class C extends State<int>{final c=TextEditingController(); bool enabled=true; void dispose(){if(enabled){c.dispose();}}}',
      flutter: true,
    );
    expect(
      r.issues.any(
        (i) =>
            i.rule == 'F03-01' &&
            i.evidence.contains('Modeled lifecycle paths'),
      ),
      isTrue,
    );
  }, timeout: limit);
  test('cleanup on both branches does not produce modeled gap', () async {
    final r = await scan(
      '${flutterImport}class C extends State<int>{final c=TextEditingController(); bool enabled=true; void dispose(){if(enabled){c.dispose();}else{c.dispose();}}}',
      flutter: true,
    );
    expect(r.issues.where((i) => i.rule == 'F03-01'), isEmpty);
  }, timeout: limit);
  test('early return before disposal is an uncovered modeled exit', () async {
    final r = await scan(
      '${flutterImport}class C extends State<int>{final c=TextEditingController(); bool enabled=true; void dispose(){if(enabled)return;c.dispose();}}',
      flutter: true,
    );
    expect(
      r.issues.any(
        (i) =>
            i.rule == 'F03-01' &&
            i.evidence.contains('Modeled lifecycle paths'),
      ),
      isTrue,
    );
  }, timeout: limit);
  test('finally cleanup is visited without certifying exception completeness', () async {
    final r = await scan(
      '${flutterImport}class C extends State<int>{final c=TextEditingController(); void dispose(){try{return;}finally{c.dispose();}}}',
      flutter: true,
    );
    expect(r.issues.where((i) => i.rule == 'F03-01'), isEmpty);
    expect(r.extended['incompleteFlowFunctions'], greaterThan(0));
  }, timeout: limit);
  test('loop body is not treated as guaranteed cleanup', () async {
    final r = await scan(
      '${flutterImport}class C extends State<int>{final c=TextEditingController(); bool enabled=false; void dispose(){while(enabled){c.dispose();break;}}}',
      flutter: true,
    );
    expect(
      r.issues.any(
        (i) =>
            i.rule == 'F03-01' &&
            i.evidence.contains('Modeled lifecycle paths'),
      ),
      isTrue,
    );
  }, timeout: limit);
  test('direct helper cleanup summary is bounded', () async {
    final r = await scan(
      '${flutterImport}class C extends State<int>{final c=TextEditingController(); void release(){c.dispose();} void dispose(){release();}}',
      flutter: true,
    );
    expect(r.extended['cleanupSummaries'], greaterThan(0));
    expect(r.extended['incompleteFlowFunctions'], greaterThan(0));
    expect(r.issues.where((i) => i.rule == 'F03-01'), isEmpty);
  }, timeout: limit);
  test('owned resource passed to another function records escape candidate', () async {
    final r = await scan(
      '${flutterImport}void consume(TextEditingController c){} class C extends State<int>{final c=TextEditingController(); void go(){consume(c);} void dispose(){c.dispose();}}',
      flutter: true,
    );
    expect(r.extended['ownershipEscapeReviews'], greaterThan(0));
  }, timeout: limit);
  test('alias reassignment does not credit unrelated cleanup', () async {
    final r = await scan(
      '${flutterImport}class C extends State<int>{final c=TextEditingController(); void dispose(){var a=c; a=TextEditingController(); a.dispose();}}',
      flutter: true,
    );
    expect(r.issues.any((i) => i.rule == 'F03-01'), isTrue);
  }, timeout: limit);
  test('guard true branch prevents modeled unsafe continuation', () async {
    final r = await scan(
      '${flutterImport}Future<void> job()async{} class C extends State<int>{Future<void> run()async{await job();if(mounted){setState((){});}}}',
      flutter: true,
    );
    expect(r.issues.where((i) => i.rule == 'F09-02'), isEmpty);
  }, timeout: limit);
  test('later await invalidates a prior mounted guard', () async {
    final r = await scan(
      '${flutterImport}Future<void> job()async{} class C extends State<int>{Future<void> run()async{await job();if(!mounted)return;await job();setState((){});}}',
      flutter: true,
    );
    expect(r.issues.where((i) => i.rule == 'F09-02'), hasLength(1));
  }, timeout: limit);
  test('branch guard does not protect sibling continuation', () async {
    final r = await scan(
      '${flutterImport}Future<void> job()async{} class C extends State<int>{Future<void> run(bool x)async{await job();if(x){if(!mounted)return;}setState((){});}}',
      flutter: true,
    );
    expect(r.issues.where((i) => i.rule == 'F09-02'), hasLength(1));
  }, timeout: limit);
  test(
    'virtual dispatch candidates include override not unrelated same name',
    () async {
      final r = await scan(
        'class A {void work(){}} class B extends A{@override void work(){}} class Unrelated{void work(){}} void run(A a){a.work();}',
      );
      final rows = (r.extended['virtualDispatchCandidates'] as List)
          .cast<Map>();
      expect(rows, isNotEmpty);
      final targets = rows
          .expand((x) => (x['targets'] as List).cast<String>())
          .toSet();
      expect(targets.where((id) => r.symbols[id]?.name == 'work').length, 2);
    },
    timeout: limit,
  );
  test('super call is not expanded into virtual override candidates', () async {
    final r = await scan(
      'class A{void work(){}} class B extends A{void go(){super.work();}}',
    );
    expect(r.extended['virtualDispatchSites'], 0);
  }, timeout: limit);
  test(
    'configured exact source and sink flow via assignment and forwarding',
    () async {
      final r = await scan(
        'String readSecret()=>"placeholder"; String forward(String x)=>x; void writeValue(String x){} void go(){final data=readSecret();final copy=forward(data);writeValue(copy);}',
        policy: '''engineering:
  semantic_taint_sources: ['package:audit_fixture/a.dart#readSecret']
  semantic_taint_sinks: ['package:audit_fixture/a.dart#writeValue']
''',
      );
      expect(r.issues.any((i) => i.rule == 'Q07-01'), isTrue);
      expect(r.extended['forwardingSummaries'], greaterThan(0));
      expect(jsonEncode(r.toJson()), isNot(contains('placeholder')));
    },
    timeout: limit,
  );
  test('clean overwrite clears taint on modeled path', () async {
    final r = await scan(
      'String readSecret()=>"placeholder"; void writeValue(String x){} void go(){var data=readSecret();data="safe";writeValue(data);}',
      policy: '''engineering:
  semantic_taint_sources: ['package:audit_fixture/a.dart#readSecret']
  semantic_taint_sinks: ['package:audit_fixture/a.dart#writeValue']
''',
    );
    expect(r.issues.where((i) => i.rule == 'Q07-01'), isEmpty);
  }, timeout: limit);
  test('unconfigured sources cannot produce taint findings', () async {
    final r = await scan(
      'String readSecret()=>"placeholder";void writeValue(String x){} void go(){writeValue(readSecret());}',
    );
    expect(r.issues.where((i) => i.rule == 'Q07-01'), isEmpty);
  }, timeout: limit);
  test('cross-file static path to exact persistence API', () async {
    final root = fixture.configured(flutter: true);
    base.put(root, 'lib/store.dart', 'void save(){} void helper(){save();}');
    base.put(
      root,
      'lib/a.dart',
      "${flutterImport}import 'store.dart'; class A extends Widget{void build(){helper();}}",
    );
    base.put(
      root,
      'refino.yaml',
      "engineering:\n  semantic_persistence_calls: ['package:audit_fixture/store.dart#save']\n",
    );
    final r = await fixture.resolved(root);
    expect(
      r.issues.any((i) => i.rule == 'A03-01' && i.path == 'lib/store.dart'),
      isTrue,
    );
  }, timeout: limit);
  test('explicit main reachability includes called private function', () async {
    final r = await scan(
      'void _live(){} void _unused(){} void main(){_live();}',
      policy: 'engineering:\n  application_entrypoints: [lib/a.dart]\n',
    );
    expect(r.extended['entrypointSymbolRoots'], 1);
    final reached = (r.extended['reachableLocalSymbols'] as List)
        .cast<String>();
    expect(reached.any((x) => r.symbols[x]?.name == '_live'), isTrue);
    expect(reached.any((x) => r.symbols[x]?.name == '_unused'), isFalse);
  }, timeout: limit);
  test('resolved state field write inventory', () async {
    final r = await scan(
      '${flutterImport}class C extends State<int>{int count=0; void go(){count=1;}}',
      flutter: true,
    );
    expect(r.extended['stateMutationOwners'], 1);
  }, timeout: limit);
  test('nullable assertion typed candidate', () async {
    final r = await scan('String go(String? value){return value!;}');
    expect(r.issues.any((i) => i.rule == 'D02-01'), isTrue);
  }, timeout: limit);
  test(
    'resolved json decoder cast distinguished from same-named local function',
    () async {
      final r = await scan(
        "import 'dart:convert' as c; Object jsonDecode(String x)=>x; Map<String,dynamic> read(String x)=>c.jsonDecode(x) as Map<String,dynamic>; String fake(String x)=>jsonDecode(x) as String;",
      );
      expect(r.issues.where((i) => i.rule == 'D02-02'), hasLength(1));
    },
    timeout: limit,
  );
  test('for-in List mutation on same declaration', () async {
    final r = await scan('void go(List<int> a){for(final x in a){a.add(x);}}');
    expect(r.issues.any((i) => i.rule == 'D04-02'), isTrue);
  }, timeout: limit);
  test('custom add method does not trigger List mutation rule', () async {
    final r = await scan(
      'class A{void add(int x){}} void go(List<int> values,A a){for(final x in values){a.add(x);}}',
    );
    expect(r.issues.where((i) => i.rule == 'D04-02'), isEmpty);
  }, timeout: limit);
  test('loop lookup on resolved List', () async {
    final r = await scan(
      'void go(List<int> a,List<int> b){for(final x in a){b.contains(x);}}',
    );
    expect(r.issues.any((i) => i.rule == 'D04-01'), isTrue);
  }, timeout: limit);
  test('flow graphs contain only offset-level edges and limitations', () async {
    final r = await scan(
      'void go(bool a){if(a){return;}else{while(a){break;}}}',
    );
    final graphs = r.extended['flowGraphs'] as List;
    expect(graphs, isNotEmpty);
    expect(r.extended['incompleteFlowFunctions'], greaterThan(0));
    expect(jsonEncode(graphs), contains('loop_body_candidate'));
    expect(
      jsonEncode(r.extended),
      anyOf(contains('bounded'), contains('Bounded')),
    );
  }, timeout: limit);
  test('taint traverses bounded forwarding and sink wrappers', () async {
    final r = await scan(
      'String readSecret()=>"placeholder"; String one(String x)=>x; String two(String x)=>one(x); void writeValue(String x){} void sinkWrapper(String x){writeValue(x);} void go(){final data=two(readSecret());sinkWrapper(data);}',
      policy: """engineering:
  semantic_taint_sources: ['package:audit_fixture/a.dart#readSecret']
  semantic_taint_sinks: ['package:audit_fixture/a.dart#writeValue']
""",
    );
    expect(r.issues.any((i) => i.rule == 'Q07-01'), isTrue);
    expect(r.extended['sinkForwardingSummaries'], greaterThan(0));
  }, timeout: limit);
}
