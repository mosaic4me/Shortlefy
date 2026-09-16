// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $CachedTripsTable extends CachedTrips
    with TableInfo<$CachedTripsTable, CachedTrip> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CachedTripsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _bookingIdMeta =
      const VerificationMeta('bookingId');
  @override
  late final GeneratedColumn<String> bookingId = GeneratedColumn<String>(
      'booking_id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _bookingCodeMeta =
      const VerificationMeta('bookingCode');
  @override
  late final GeneratedColumn<String> bookingCode = GeneratedColumn<String>(
      'booking_code', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
      'title', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _checkInMeta =
      const VerificationMeta('checkIn');
  @override
  late final GeneratedColumn<DateTime> checkIn = GeneratedColumn<DateTime>(
      'check_in', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _checkOutMeta =
      const VerificationMeta('checkOut');
  @override
  late final GeneratedColumn<DateTime> checkOut = GeneratedColumn<DateTime>(
      'check_out', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
      'status', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns =>
      [bookingId, bookingCode, title, checkIn, checkOut, status];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'cached_trips';
  @override
  VerificationContext validateIntegrity(Insertable<CachedTrip> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('booking_id')) {
      context.handle(_bookingIdMeta,
          bookingId.isAcceptableOrUnknown(data['booking_id']!, _bookingIdMeta));
    } else if (isInserting) {
      context.missing(_bookingIdMeta);
    }
    if (data.containsKey('booking_code')) {
      context.handle(
          _bookingCodeMeta,
          bookingCode.isAcceptableOrUnknown(
              data['booking_code']!, _bookingCodeMeta));
    } else if (isInserting) {
      context.missing(_bookingCodeMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
          _titleMeta, title.isAcceptableOrUnknown(data['title']!, _titleMeta));
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('check_in')) {
      context.handle(_checkInMeta,
          checkIn.isAcceptableOrUnknown(data['check_in']!, _checkInMeta));
    } else if (isInserting) {
      context.missing(_checkInMeta);
    }
    if (data.containsKey('check_out')) {
      context.handle(_checkOutMeta,
          checkOut.isAcceptableOrUnknown(data['check_out']!, _checkOutMeta));
    } else if (isInserting) {
      context.missing(_checkOutMeta);
    }
    if (data.containsKey('status')) {
      context.handle(_statusMeta,
          status.isAcceptableOrUnknown(data['status']!, _statusMeta));
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {bookingId};
  @override
  CachedTrip map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CachedTrip(
      bookingId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}booking_id'])!,
      bookingCode: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}booking_code'])!,
      title: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}title'])!,
      checkIn: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}check_in'])!,
      checkOut: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}check_out'])!,
      status: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}status'])!,
    );
  }

  @override
  $CachedTripsTable createAlias(String alias) {
    return $CachedTripsTable(attachedDatabase, alias);
  }
}

class CachedTrip extends DataClass implements Insertable<CachedTrip> {
  final String bookingId;
  final String bookingCode;
  final String title;
  final DateTime checkIn;
  final DateTime checkOut;
  final String status;
  const CachedTrip(
      {required this.bookingId,
      required this.bookingCode,
      required this.title,
      required this.checkIn,
      required this.checkOut,
      required this.status});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['booking_id'] = Variable<String>(bookingId);
    map['booking_code'] = Variable<String>(bookingCode);
    map['title'] = Variable<String>(title);
    map['check_in'] = Variable<DateTime>(checkIn);
    map['check_out'] = Variable<DateTime>(checkOut);
    map['status'] = Variable<String>(status);
    return map;
  }

  CachedTripsCompanion toCompanion(bool nullToAbsent) {
    return CachedTripsCompanion(
      bookingId: Value(bookingId),
      bookingCode: Value(bookingCode),
      title: Value(title),
      checkIn: Value(checkIn),
      checkOut: Value(checkOut),
      status: Value(status),
    );
  }

  factory CachedTrip.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CachedTrip(
      bookingId: serializer.fromJson<String>(json['bookingId']),
      bookingCode: serializer.fromJson<String>(json['bookingCode']),
      title: serializer.fromJson<String>(json['title']),
      checkIn: serializer.fromJson<DateTime>(json['checkIn']),
      checkOut: serializer.fromJson<DateTime>(json['checkOut']),
      status: serializer.fromJson<String>(json['status']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'bookingId': serializer.toJson<String>(bookingId),
      'bookingCode': serializer.toJson<String>(bookingCode),
      'title': serializer.toJson<String>(title),
      'checkIn': serializer.toJson<DateTime>(checkIn),
      'checkOut': serializer.toJson<DateTime>(checkOut),
      'status': serializer.toJson<String>(status),
    };
  }

  CachedTrip copyWith(
          {String? bookingId,
          String? bookingCode,
          String? title,
          DateTime? checkIn,
          DateTime? checkOut,
          String? status}) =>
      CachedTrip(
        bookingId: bookingId ?? this.bookingId,
        bookingCode: bookingCode ?? this.bookingCode,
        title: title ?? this.title,
        checkIn: checkIn ?? this.checkIn,
        checkOut: checkOut ?? this.checkOut,
        status: status ?? this.status,
      );
  CachedTrip copyWithCompanion(CachedTripsCompanion data) {
    return CachedTrip(
      bookingId: data.bookingId.present ? data.bookingId.value : this.bookingId,
      bookingCode:
          data.bookingCode.present ? data.bookingCode.value : this.bookingCode,
      title: data.title.present ? data.title.value : this.title,
      checkIn: data.checkIn.present ? data.checkIn.value : this.checkIn,
      checkOut: data.checkOut.present ? data.checkOut.value : this.checkOut,
      status: data.status.present ? data.status.value : this.status,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CachedTrip(')
          ..write('bookingId: $bookingId, ')
          ..write('bookingCode: $bookingCode, ')
          ..write('title: $title, ')
          ..write('checkIn: $checkIn, ')
          ..write('checkOut: $checkOut, ')
          ..write('status: $status')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(bookingId, bookingCode, title, checkIn, checkOut, status);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CachedTrip &&
          other.bookingId == this.bookingId &&
          other.bookingCode == this.bookingCode &&
          other.title == this.title &&
          other.checkIn == this.checkIn &&
          other.checkOut == this.checkOut &&
          other.status == this.status);
}

class CachedTripsCompanion extends UpdateCompanion<CachedTrip> {
  final Value<String> bookingId;
  final Value<String> bookingCode;
  final Value<String> title;
  final Value<DateTime> checkIn;
  final Value<DateTime> checkOut;
  final Value<String> status;
  final Value<int> rowid;
  const CachedTripsCompanion({
    this.bookingId = const Value.absent(),
    this.bookingCode = const Value.absent(),
    this.title = const Value.absent(),
    this.checkIn = const Value.absent(),
    this.checkOut = const Value.absent(),
    this.status = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CachedTripsCompanion.insert({
    required String bookingId,
    required String bookingCode,
    required String title,
    required DateTime checkIn,
    required DateTime checkOut,
    required String status,
    this.rowid = const Value.absent(),
  })  : bookingId = Value(bookingId),
        bookingCode = Value(bookingCode),
        title = Value(title),
        checkIn = Value(checkIn),
        checkOut = Value(checkOut),
        status = Value(status);
  static Insertable<CachedTrip> custom({
    Expression<String>? bookingId,
    Expression<String>? bookingCode,
    Expression<String>? title,
    Expression<DateTime>? checkIn,
    Expression<DateTime>? checkOut,
    Expression<String>? status,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (bookingId != null) 'booking_id': bookingId,
      if (bookingCode != null) 'booking_code': bookingCode,
      if (title != null) 'title': title,
      if (checkIn != null) 'check_in': checkIn,
      if (checkOut != null) 'check_out': checkOut,
      if (status != null) 'status': status,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CachedTripsCompanion copyWith(
      {Value<String>? bookingId,
      Value<String>? bookingCode,
      Value<String>? title,
      Value<DateTime>? checkIn,
      Value<DateTime>? checkOut,
      Value<String>? status,
      Value<int>? rowid}) {
    return CachedTripsCompanion(
      bookingId: bookingId ?? this.bookingId,
      bookingCode: bookingCode ?? this.bookingCode,
      title: title ?? this.title,
      checkIn: checkIn ?? this.checkIn,
      checkOut: checkOut ?? this.checkOut,
      status: status ?? this.status,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (bookingId.present) {
      map['booking_id'] = Variable<String>(bookingId.value);
    }
    if (bookingCode.present) {
      map['booking_code'] = Variable<String>(bookingCode.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (checkIn.present) {
      map['check_in'] = Variable<DateTime>(checkIn.value);
    }
    if (checkOut.present) {
      map['check_out'] = Variable<DateTime>(checkOut.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CachedTripsCompanion(')
          ..write('bookingId: $bookingId, ')
          ..write('bookingCode: $bookingCode, ')
          ..write('title: $title, ')
          ..write('checkIn: $checkIn, ')
          ..write('checkOut: $checkOut, ')
          ..write('status: $status, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$ShortlefyDb extends GeneratedDatabase {
  _$ShortlefyDb(QueryExecutor e) : super(e);
  $ShortlefyDbManager get managers => $ShortlefyDbManager(this);
  late final $CachedTripsTable cachedTrips = $CachedTripsTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [cachedTrips];
}

typedef $$CachedTripsTableCreateCompanionBuilder = CachedTripsCompanion
    Function({
  required String bookingId,
  required String bookingCode,
  required String title,
  required DateTime checkIn,
  required DateTime checkOut,
  required String status,
  Value<int> rowid,
});
typedef $$CachedTripsTableUpdateCompanionBuilder = CachedTripsCompanion
    Function({
  Value<String> bookingId,
  Value<String> bookingCode,
  Value<String> title,
  Value<DateTime> checkIn,
  Value<DateTime> checkOut,
  Value<String> status,
  Value<int> rowid,
});

class $$CachedTripsTableFilterComposer
    extends Composer<_$ShortlefyDb, $CachedTripsTable> {
  $$CachedTripsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get bookingId => $composableBuilder(
      column: $table.bookingId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get bookingCode => $composableBuilder(
      column: $table.bookingCode, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get title => $composableBuilder(
      column: $table.title, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get checkIn => $composableBuilder(
      column: $table.checkIn, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get checkOut => $composableBuilder(
      column: $table.checkOut, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get status => $composableBuilder(
      column: $table.status, builder: (column) => ColumnFilters(column));
}

class $$CachedTripsTableOrderingComposer
    extends Composer<_$ShortlefyDb, $CachedTripsTable> {
  $$CachedTripsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get bookingId => $composableBuilder(
      column: $table.bookingId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get bookingCode => $composableBuilder(
      column: $table.bookingCode, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get title => $composableBuilder(
      column: $table.title, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get checkIn => $composableBuilder(
      column: $table.checkIn, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get checkOut => $composableBuilder(
      column: $table.checkOut, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get status => $composableBuilder(
      column: $table.status, builder: (column) => ColumnOrderings(column));
}

class $$CachedTripsTableAnnotationComposer
    extends Composer<_$ShortlefyDb, $CachedTripsTable> {
  $$CachedTripsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get bookingId =>
      $composableBuilder(column: $table.bookingId, builder: (column) => column);

  GeneratedColumn<String> get bookingCode => $composableBuilder(
      column: $table.bookingCode, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<DateTime> get checkIn =>
      $composableBuilder(column: $table.checkIn, builder: (column) => column);

  GeneratedColumn<DateTime> get checkOut =>
      $composableBuilder(column: $table.checkOut, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);
}

class $$CachedTripsTableTableManager extends RootTableManager<
    _$ShortlefyDb,
    $CachedTripsTable,
    CachedTrip,
    $$CachedTripsTableFilterComposer,
    $$CachedTripsTableOrderingComposer,
    $$CachedTripsTableAnnotationComposer,
    $$CachedTripsTableCreateCompanionBuilder,
    $$CachedTripsTableUpdateCompanionBuilder,
    (CachedTrip, BaseReferences<_$ShortlefyDb, $CachedTripsTable, CachedTrip>),
    CachedTrip,
    PrefetchHooks Function()> {
  $$CachedTripsTableTableManager(_$ShortlefyDb db, $CachedTripsTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CachedTripsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CachedTripsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CachedTripsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> bookingId = const Value.absent(),
            Value<String> bookingCode = const Value.absent(),
            Value<String> title = const Value.absent(),
            Value<DateTime> checkIn = const Value.absent(),
            Value<DateTime> checkOut = const Value.absent(),
            Value<String> status = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              CachedTripsCompanion(
            bookingId: bookingId,
            bookingCode: bookingCode,
            title: title,
            checkIn: checkIn,
            checkOut: checkOut,
            status: status,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required String bookingId,
            required String bookingCode,
            required String title,
            required DateTime checkIn,
            required DateTime checkOut,
            required String status,
            Value<int> rowid = const Value.absent(),
          }) =>
              CachedTripsCompanion.insert(
            bookingId: bookingId,
            bookingCode: bookingCode,
            title: title,
            checkIn: checkIn,
            checkOut: checkOut,
            status: status,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable<$CachedTripsTable, CachedTrip>(table),
                    BaseReferences<_$ShortlefyDb, $CachedTripsTable,
                        CachedTrip>(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$CachedTripsTableProcessedTableManager = ProcessedTableManager<
    _$ShortlefyDb,
    $CachedTripsTable,
    CachedTrip,
    $$CachedTripsTableFilterComposer,
    $$CachedTripsTableOrderingComposer,
    $$CachedTripsTableAnnotationComposer,
    $$CachedTripsTableCreateCompanionBuilder,
    $$CachedTripsTableUpdateCompanionBuilder,
    (CachedTrip, BaseReferences<_$ShortlefyDb, $CachedTripsTable, CachedTrip>),
    CachedTrip,
    PrefetchHooks Function()>;

class $ShortlefyDbManager {
  final _$ShortlefyDb _db;
  $ShortlefyDbManager(this._db);
  $$CachedTripsTableTableManager get cachedTrips =>
      $$CachedTripsTableTableManager(_db, _db.cachedTrips);
}
