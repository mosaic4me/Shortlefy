import 'package:drift/drift.dart';
import 'package:drift/native.dart';

part 'database.g.dart';

// Offline-viewable trip/booking history ONLY — never source of truth for
// availability or payment state (§2.3 / §11.1).
// Run: flutter pub run build_runner build --delete-conflicting-outputs
class CachedTrips extends Table {
  TextColumn get bookingId => text()();
  TextColumn get bookingCode => text()();
  TextColumn get title => text()();
  DateTimeColumn get checkIn => dateTime()();
  DateTimeColumn get checkOut => dateTime()();
  TextColumn get status => text()();
  @override Set<Column> get primaryKey => {bookingId};
}

@DriftDatabase(tables: [CachedTrips])
class ShortlefyDb extends _$ShortlefyDb {
  ShortlefyDb() : super(NativeDatabase.memory());
  @override int get schemaVersion => 1;
}
