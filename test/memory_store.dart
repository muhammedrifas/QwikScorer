import 'package:crease/data/store.dart';

class MemoryStore implements LocalStore {
  final records=<String,String>{};
  String? old;
  bool fail=false;
  @override
  Future<String?> read(String key) async=>records[key];
  @override
  Future<String?> legacy() async=>old;
  @override
  Future<void> change(Map<String,String> writes,List<String> deletes) async {
    if(fail)throw StateError('Storage unavailable');
    records.addAll(writes);
    for(final id in deletes){records.remove(id);}
  }
}
