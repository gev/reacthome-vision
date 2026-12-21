import 'package:vision/store/revision.dart';

sealed class DbCommand {}

class LookupCmd extends DbCommand {
  final String key;
  LookupCmd(this.key);
}

class SelectAllCmd extends DbCommand {}

class StoreCmd extends DbCommand {
  final String key;
  final Revision<String, int> value;
  StoreCmd(this.key, this.value);
}

class DisposeCmd extends DbCommand {}
