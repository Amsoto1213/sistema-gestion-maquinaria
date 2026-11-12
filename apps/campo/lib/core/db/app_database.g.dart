// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $ColaSalidaTable extends ColaSalida
    with TableInfo<$ColaSalidaTable, ColaSalidaData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ColaSalidaTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _clientIdMeta = const VerificationMeta(
    'clientId',
  );
  @override
  late final GeneratedColumn<String> clientId = GeneratedColumn<String>(
    'client_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _tipoMeta = const VerificationMeta('tipo');
  @override
  late final GeneratedColumn<String> tipo = GeneratedColumn<String>(
    'tipo',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _capturadoEnMeta = const VerificationMeta(
    'capturadoEn',
  );
  @override
  late final GeneratedColumn<DateTime> capturadoEn = GeneratedColumn<DateTime>(
    'capturado_en',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _estadoMeta = const VerificationMeta('estado');
  @override
  late final GeneratedColumn<String> estado = GeneratedColumn<String>(
    'estado',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('pendiente'),
  );
  static const VerificationMeta _intentosMeta = const VerificationMeta(
    'intentos',
  );
  @override
  late final GeneratedColumn<int> intentos = GeneratedColumn<int>(
    'intentos',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _ultimoErrorMeta = const VerificationMeta(
    'ultimoError',
  );
  @override
  late final GeneratedColumn<String> ultimoError = GeneratedColumn<String>(
    'ultimo_error',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _avisadoEnMeta = const VerificationMeta(
    'avisadoEn',
  );
  @override
  late final GeneratedColumn<DateTime> avisadoEn = GeneratedColumn<DateTime>(
    'avisado_en',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _ultimoRechazoEnMeta = const VerificationMeta(
    'ultimoRechazoEn',
  );
  @override
  late final GeneratedColumn<DateTime> ultimoRechazoEn =
      GeneratedColumn<DateTime>(
        'ultimo_rechazo_en',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _enviandoDesdeMeta = const VerificationMeta(
    'enviandoDesde',
  );
  @override
  late final GeneratedColumn<DateTime> enviandoDesde =
      GeneratedColumn<DateTime>(
        'enviando_desde',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _creadoEnMeta = const VerificationMeta(
    'creadoEn',
  );
  @override
  late final GeneratedColumn<DateTime> creadoEn = GeneratedColumn<DateTime>(
    'creado_en',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  @override
  List<GeneratedColumn> get $columns => [
    clientId,
    tipo,
    payload,
    capturadoEn,
    estado,
    intentos,
    ultimoError,
    avisadoEn,
    ultimoRechazoEn,
    enviandoDesde,
    creadoEn,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'cola_salida';
  @override
  VerificationContext validateIntegrity(
    Insertable<ColaSalidaData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('client_id')) {
      context.handle(
        _clientIdMeta,
        clientId.isAcceptableOrUnknown(data['client_id']!, _clientIdMeta),
      );
    } else if (isInserting) {
      context.missing(_clientIdMeta);
    }
    if (data.containsKey('tipo')) {
      context.handle(
        _tipoMeta,
        tipo.isAcceptableOrUnknown(data['tipo']!, _tipoMeta),
      );
    } else if (isInserting) {
      context.missing(_tipoMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    } else if (isInserting) {
      context.missing(_payloadMeta);
    }
    if (data.containsKey('capturado_en')) {
      context.handle(
        _capturadoEnMeta,
        capturadoEn.isAcceptableOrUnknown(
          data['capturado_en']!,
          _capturadoEnMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_capturadoEnMeta);
    }
    if (data.containsKey('estado')) {
      context.handle(
        _estadoMeta,
        estado.isAcceptableOrUnknown(data['estado']!, _estadoMeta),
      );
    }
    if (data.containsKey('intentos')) {
      context.handle(
        _intentosMeta,
        intentos.isAcceptableOrUnknown(data['intentos']!, _intentosMeta),
      );
    }
    if (data.containsKey('ultimo_error')) {
      context.handle(
        _ultimoErrorMeta,
        ultimoError.isAcceptableOrUnknown(
          data['ultimo_error']!,
          _ultimoErrorMeta,
        ),
      );
    }
    if (data.containsKey('avisado_en')) {
      context.handle(
        _avisadoEnMeta,
        avisadoEn.isAcceptableOrUnknown(data['avisado_en']!, _avisadoEnMeta),
      );
    }
    if (data.containsKey('ultimo_rechazo_en')) {
      context.handle(
        _ultimoRechazoEnMeta,
        ultimoRechazoEn.isAcceptableOrUnknown(
          data['ultimo_rechazo_en']!,
          _ultimoRechazoEnMeta,
        ),
      );
    }
    if (data.containsKey('enviando_desde')) {
      context.handle(
        _enviandoDesdeMeta,
        enviandoDesde.isAcceptableOrUnknown(
          data['enviando_desde']!,
          _enviandoDesdeMeta,
        ),
      );
    }
    if (data.containsKey('creado_en')) {
      context.handle(
        _creadoEnMeta,
        creadoEn.isAcceptableOrUnknown(data['creado_en']!, _creadoEnMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {clientId};
  @override
  ColaSalidaData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ColaSalidaData(
      clientId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}client_id'],
      )!,
      tipo: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tipo'],
      )!,
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
      capturadoEn: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}capturado_en'],
      )!,
      estado: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}estado'],
      )!,
      intentos: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}intentos'],
      )!,
      ultimoError: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}ultimo_error'],
      ),
      avisadoEn: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}avisado_en'],
      ),
      ultimoRechazoEn: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}ultimo_rechazo_en'],
      ),
      enviandoDesde: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}enviando_desde'],
      ),
      creadoEn: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}creado_en'],
      )!,
    );
  }

  @override
  $ColaSalidaTable createAlias(String alias) {
    return $ColaSalidaTable(attachedDatabase, alias);
  }
}

class ColaSalidaData extends DataClass implements Insertable<ColaSalidaData> {
  /// UUID generado en el celular. Clave primaria: un registro por reporte.
  final String clientId;

  /// Qué RPC o tabla recibe este registro, p. ej. 'reporte_diario'.
  final String tipo;

  /// El reporte completo, como JSON, listo para enviar tal cual.
  final String payload;

  /// Hora del celular en que se guardó (va en el payload como `capturado_en`,
  /// y se repite aquí para ordenar y mostrar la cola sin decodificar el JSON).
  final DateTime capturadoEn;

  /// 'pendiente' | 'enviado' | 'error'.
  final String estado;
  final int intentos;
  final String? ultimoError;

  /// Cuándo el servidor recibió el aviso de este rechazo (`envios_fallidos`):
  /// con valor, la administradora ya está enterada. Esquema v2.
  final DateTime? avisadoEn;

  /// Último rechazo del servidor. Después de un rechazo se espera antes de
  /// reintentar: si no, cada cambio de red (datos, wifi...) gastaría un
  /// intento. Esquema v3.
  final DateTime? ultimoRechazoEn;

  /// Una pasada de envío lo apartó (la app o la tarea de WorkManager, que
  /// corren a la vez): la otra lo salta. Vence solo si la pasada se cortó.
  /// Esquema v4.
  final DateTime? enviandoDesde;
  final DateTime creadoEn;
  const ColaSalidaData({
    required this.clientId,
    required this.tipo,
    required this.payload,
    required this.capturadoEn,
    required this.estado,
    required this.intentos,
    this.ultimoError,
    this.avisadoEn,
    this.ultimoRechazoEn,
    this.enviandoDesde,
    required this.creadoEn,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['client_id'] = Variable<String>(clientId);
    map['tipo'] = Variable<String>(tipo);
    map['payload'] = Variable<String>(payload);
    map['capturado_en'] = Variable<DateTime>(capturadoEn);
    map['estado'] = Variable<String>(estado);
    map['intentos'] = Variable<int>(intentos);
    if (!nullToAbsent || ultimoError != null) {
      map['ultimo_error'] = Variable<String>(ultimoError);
    }
    if (!nullToAbsent || avisadoEn != null) {
      map['avisado_en'] = Variable<DateTime>(avisadoEn);
    }
    if (!nullToAbsent || ultimoRechazoEn != null) {
      map['ultimo_rechazo_en'] = Variable<DateTime>(ultimoRechazoEn);
    }
    if (!nullToAbsent || enviandoDesde != null) {
      map['enviando_desde'] = Variable<DateTime>(enviandoDesde);
    }
    map['creado_en'] = Variable<DateTime>(creadoEn);
    return map;
  }

  ColaSalidaCompanion toCompanion(bool nullToAbsent) {
    return ColaSalidaCompanion(
      clientId: Value(clientId),
      tipo: Value(tipo),
      payload: Value(payload),
      capturadoEn: Value(capturadoEn),
      estado: Value(estado),
      intentos: Value(intentos),
      ultimoError: ultimoError == null && nullToAbsent
          ? const Value.absent()
          : Value(ultimoError),
      avisadoEn: avisadoEn == null && nullToAbsent
          ? const Value.absent()
          : Value(avisadoEn),
      ultimoRechazoEn: ultimoRechazoEn == null && nullToAbsent
          ? const Value.absent()
          : Value(ultimoRechazoEn),
      enviandoDesde: enviandoDesde == null && nullToAbsent
          ? const Value.absent()
          : Value(enviandoDesde),
      creadoEn: Value(creadoEn),
    );
  }

  factory ColaSalidaData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ColaSalidaData(
      clientId: serializer.fromJson<String>(json['clientId']),
      tipo: serializer.fromJson<String>(json['tipo']),
      payload: serializer.fromJson<String>(json['payload']),
      capturadoEn: serializer.fromJson<DateTime>(json['capturadoEn']),
      estado: serializer.fromJson<String>(json['estado']),
      intentos: serializer.fromJson<int>(json['intentos']),
      ultimoError: serializer.fromJson<String?>(json['ultimoError']),
      avisadoEn: serializer.fromJson<DateTime?>(json['avisadoEn']),
      ultimoRechazoEn: serializer.fromJson<DateTime?>(json['ultimoRechazoEn']),
      enviandoDesde: serializer.fromJson<DateTime?>(json['enviandoDesde']),
      creadoEn: serializer.fromJson<DateTime>(json['creadoEn']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'clientId': serializer.toJson<String>(clientId),
      'tipo': serializer.toJson<String>(tipo),
      'payload': serializer.toJson<String>(payload),
      'capturadoEn': serializer.toJson<DateTime>(capturadoEn),
      'estado': serializer.toJson<String>(estado),
      'intentos': serializer.toJson<int>(intentos),
      'ultimoError': serializer.toJson<String?>(ultimoError),
      'avisadoEn': serializer.toJson<DateTime?>(avisadoEn),
      'ultimoRechazoEn': serializer.toJson<DateTime?>(ultimoRechazoEn),
      'enviandoDesde': serializer.toJson<DateTime?>(enviandoDesde),
      'creadoEn': serializer.toJson<DateTime>(creadoEn),
    };
  }

  ColaSalidaData copyWith({
    String? clientId,
    String? tipo,
    String? payload,
    DateTime? capturadoEn,
    String? estado,
    int? intentos,
    Value<String?> ultimoError = const Value.absent(),
    Value<DateTime?> avisadoEn = const Value.absent(),
    Value<DateTime?> ultimoRechazoEn = const Value.absent(),
    Value<DateTime?> enviandoDesde = const Value.absent(),
    DateTime? creadoEn,
  }) => ColaSalidaData(
    clientId: clientId ?? this.clientId,
    tipo: tipo ?? this.tipo,
    payload: payload ?? this.payload,
    capturadoEn: capturadoEn ?? this.capturadoEn,
    estado: estado ?? this.estado,
    intentos: intentos ?? this.intentos,
    ultimoError: ultimoError.present ? ultimoError.value : this.ultimoError,
    avisadoEn: avisadoEn.present ? avisadoEn.value : this.avisadoEn,
    ultimoRechazoEn: ultimoRechazoEn.present
        ? ultimoRechazoEn.value
        : this.ultimoRechazoEn,
    enviandoDesde: enviandoDesde.present
        ? enviandoDesde.value
        : this.enviandoDesde,
    creadoEn: creadoEn ?? this.creadoEn,
  );
  ColaSalidaData copyWithCompanion(ColaSalidaCompanion data) {
    return ColaSalidaData(
      clientId: data.clientId.present ? data.clientId.value : this.clientId,
      tipo: data.tipo.present ? data.tipo.value : this.tipo,
      payload: data.payload.present ? data.payload.value : this.payload,
      capturadoEn: data.capturadoEn.present
          ? data.capturadoEn.value
          : this.capturadoEn,
      estado: data.estado.present ? data.estado.value : this.estado,
      intentos: data.intentos.present ? data.intentos.value : this.intentos,
      ultimoError: data.ultimoError.present
          ? data.ultimoError.value
          : this.ultimoError,
      avisadoEn: data.avisadoEn.present ? data.avisadoEn.value : this.avisadoEn,
      ultimoRechazoEn: data.ultimoRechazoEn.present
          ? data.ultimoRechazoEn.value
          : this.ultimoRechazoEn,
      enviandoDesde: data.enviandoDesde.present
          ? data.enviandoDesde.value
          : this.enviandoDesde,
      creadoEn: data.creadoEn.present ? data.creadoEn.value : this.creadoEn,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ColaSalidaData(')
          ..write('clientId: $clientId, ')
          ..write('tipo: $tipo, ')
          ..write('payload: $payload, ')
          ..write('capturadoEn: $capturadoEn, ')
          ..write('estado: $estado, ')
          ..write('intentos: $intentos, ')
          ..write('ultimoError: $ultimoError, ')
          ..write('avisadoEn: $avisadoEn, ')
          ..write('ultimoRechazoEn: $ultimoRechazoEn, ')
          ..write('enviandoDesde: $enviandoDesde, ')
          ..write('creadoEn: $creadoEn')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    clientId,
    tipo,
    payload,
    capturadoEn,
    estado,
    intentos,
    ultimoError,
    avisadoEn,
    ultimoRechazoEn,
    enviandoDesde,
    creadoEn,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ColaSalidaData &&
          other.clientId == this.clientId &&
          other.tipo == this.tipo &&
          other.payload == this.payload &&
          other.capturadoEn == this.capturadoEn &&
          other.estado == this.estado &&
          other.intentos == this.intentos &&
          other.ultimoError == this.ultimoError &&
          other.avisadoEn == this.avisadoEn &&
          other.ultimoRechazoEn == this.ultimoRechazoEn &&
          other.enviandoDesde == this.enviandoDesde &&
          other.creadoEn == this.creadoEn);
}

class ColaSalidaCompanion extends UpdateCompanion<ColaSalidaData> {
  final Value<String> clientId;
  final Value<String> tipo;
  final Value<String> payload;
  final Value<DateTime> capturadoEn;
  final Value<String> estado;
  final Value<int> intentos;
  final Value<String?> ultimoError;
  final Value<DateTime?> avisadoEn;
  final Value<DateTime?> ultimoRechazoEn;
  final Value<DateTime?> enviandoDesde;
  final Value<DateTime> creadoEn;
  final Value<int> rowid;
  const ColaSalidaCompanion({
    this.clientId = const Value.absent(),
    this.tipo = const Value.absent(),
    this.payload = const Value.absent(),
    this.capturadoEn = const Value.absent(),
    this.estado = const Value.absent(),
    this.intentos = const Value.absent(),
    this.ultimoError = const Value.absent(),
    this.avisadoEn = const Value.absent(),
    this.ultimoRechazoEn = const Value.absent(),
    this.enviandoDesde = const Value.absent(),
    this.creadoEn = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ColaSalidaCompanion.insert({
    required String clientId,
    required String tipo,
    required String payload,
    required DateTime capturadoEn,
    this.estado = const Value.absent(),
    this.intentos = const Value.absent(),
    this.ultimoError = const Value.absent(),
    this.avisadoEn = const Value.absent(),
    this.ultimoRechazoEn = const Value.absent(),
    this.enviandoDesde = const Value.absent(),
    this.creadoEn = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : clientId = Value(clientId),
       tipo = Value(tipo),
       payload = Value(payload),
       capturadoEn = Value(capturadoEn);
  static Insertable<ColaSalidaData> custom({
    Expression<String>? clientId,
    Expression<String>? tipo,
    Expression<String>? payload,
    Expression<DateTime>? capturadoEn,
    Expression<String>? estado,
    Expression<int>? intentos,
    Expression<String>? ultimoError,
    Expression<DateTime>? avisadoEn,
    Expression<DateTime>? ultimoRechazoEn,
    Expression<DateTime>? enviandoDesde,
    Expression<DateTime>? creadoEn,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (clientId != null) 'client_id': clientId,
      if (tipo != null) 'tipo': tipo,
      if (payload != null) 'payload': payload,
      if (capturadoEn != null) 'capturado_en': capturadoEn,
      if (estado != null) 'estado': estado,
      if (intentos != null) 'intentos': intentos,
      if (ultimoError != null) 'ultimo_error': ultimoError,
      if (avisadoEn != null) 'avisado_en': avisadoEn,
      if (ultimoRechazoEn != null) 'ultimo_rechazo_en': ultimoRechazoEn,
      if (enviandoDesde != null) 'enviando_desde': enviandoDesde,
      if (creadoEn != null) 'creado_en': creadoEn,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ColaSalidaCompanion copyWith({
    Value<String>? clientId,
    Value<String>? tipo,
    Value<String>? payload,
    Value<DateTime>? capturadoEn,
    Value<String>? estado,
    Value<int>? intentos,
    Value<String?>? ultimoError,
    Value<DateTime?>? avisadoEn,
    Value<DateTime?>? ultimoRechazoEn,
    Value<DateTime?>? enviandoDesde,
    Value<DateTime>? creadoEn,
    Value<int>? rowid,
  }) {
    return ColaSalidaCompanion(
      clientId: clientId ?? this.clientId,
      tipo: tipo ?? this.tipo,
      payload: payload ?? this.payload,
      capturadoEn: capturadoEn ?? this.capturadoEn,
      estado: estado ?? this.estado,
      intentos: intentos ?? this.intentos,
      ultimoError: ultimoError ?? this.ultimoError,
      avisadoEn: avisadoEn ?? this.avisadoEn,
      ultimoRechazoEn: ultimoRechazoEn ?? this.ultimoRechazoEn,
      enviandoDesde: enviandoDesde ?? this.enviandoDesde,
      creadoEn: creadoEn ?? this.creadoEn,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (clientId.present) {
      map['client_id'] = Variable<String>(clientId.value);
    }
    if (tipo.present) {
      map['tipo'] = Variable<String>(tipo.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (capturadoEn.present) {
      map['capturado_en'] = Variable<DateTime>(capturadoEn.value);
    }
    if (estado.present) {
      map['estado'] = Variable<String>(estado.value);
    }
    if (intentos.present) {
      map['intentos'] = Variable<int>(intentos.value);
    }
    if (ultimoError.present) {
      map['ultimo_error'] = Variable<String>(ultimoError.value);
    }
    if (avisadoEn.present) {
      map['avisado_en'] = Variable<DateTime>(avisadoEn.value);
    }
    if (ultimoRechazoEn.present) {
      map['ultimo_rechazo_en'] = Variable<DateTime>(ultimoRechazoEn.value);
    }
    if (enviandoDesde.present) {
      map['enviando_desde'] = Variable<DateTime>(enviandoDesde.value);
    }
    if (creadoEn.present) {
      map['creado_en'] = Variable<DateTime>(creadoEn.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ColaSalidaCompanion(')
          ..write('clientId: $clientId, ')
          ..write('tipo: $tipo, ')
          ..write('payload: $payload, ')
          ..write('capturadoEn: $capturadoEn, ')
          ..write('estado: $estado, ')
          ..write('intentos: $intentos, ')
          ..write('ultimoError: $ultimoError, ')
          ..write('avisadoEn: $avisadoEn, ')
          ..write('ultimoRechazoEn: $ultimoRechazoEn, ')
          ..write('enviandoDesde: $enviandoDesde, ')
          ..write('creadoEn: $creadoEn, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $CacheDatosCampoTable extends CacheDatosCampo
    with TableInfo<$CacheDatosCampoTable, CacheDatosCampoData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CacheDatosCampoTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _jsonMeta = const VerificationMeta('json');
  @override
  late final GeneratedColumn<String> json = GeneratedColumn<String>(
    'json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _generadoEnMeta = const VerificationMeta(
    'generadoEn',
  );
  @override
  late final GeneratedColumn<DateTime> generadoEn = GeneratedColumn<DateTime>(
    'generado_en',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, json, generadoEn];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'cache_datos_campo';
  @override
  VerificationContext validateIntegrity(
    Insertable<CacheDatosCampoData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('json')) {
      context.handle(
        _jsonMeta,
        json.isAcceptableOrUnknown(data['json']!, _jsonMeta),
      );
    } else if (isInserting) {
      context.missing(_jsonMeta);
    }
    if (data.containsKey('generado_en')) {
      context.handle(
        _generadoEnMeta,
        generadoEn.isAcceptableOrUnknown(data['generado_en']!, _generadoEnMeta),
      );
    } else if (isInserting) {
      context.missing(_generadoEnMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  CacheDatosCampoData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CacheDatosCampoData(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      json: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}json'],
      )!,
      generadoEn: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}generado_en'],
      )!,
    );
  }

  @override
  $CacheDatosCampoTable createAlias(String alias) {
    return $CacheDatosCampoTable(attachedDatabase, alias);
  }
}

class CacheDatosCampoData extends DataClass
    implements Insertable<CacheDatosCampoData> {
  final int id;
  final String json;
  final DateTime generadoEn;
  const CacheDatosCampoData({
    required this.id,
    required this.json,
    required this.generadoEn,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['json'] = Variable<String>(json);
    map['generado_en'] = Variable<DateTime>(generadoEn);
    return map;
  }

  CacheDatosCampoCompanion toCompanion(bool nullToAbsent) {
    return CacheDatosCampoCompanion(
      id: Value(id),
      json: Value(json),
      generadoEn: Value(generadoEn),
    );
  }

  factory CacheDatosCampoData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CacheDatosCampoData(
      id: serializer.fromJson<int>(json['id']),
      json: serializer.fromJson<String>(json['json']),
      generadoEn: serializer.fromJson<DateTime>(json['generadoEn']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'json': serializer.toJson<String>(json),
      'generadoEn': serializer.toJson<DateTime>(generadoEn),
    };
  }

  CacheDatosCampoData copyWith({int? id, String? json, DateTime? generadoEn}) =>
      CacheDatosCampoData(
        id: id ?? this.id,
        json: json ?? this.json,
        generadoEn: generadoEn ?? this.generadoEn,
      );
  CacheDatosCampoData copyWithCompanion(CacheDatosCampoCompanion data) {
    return CacheDatosCampoData(
      id: data.id.present ? data.id.value : this.id,
      json: data.json.present ? data.json.value : this.json,
      generadoEn: data.generadoEn.present
          ? data.generadoEn.value
          : this.generadoEn,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CacheDatosCampoData(')
          ..write('id: $id, ')
          ..write('json: $json, ')
          ..write('generadoEn: $generadoEn')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, json, generadoEn);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CacheDatosCampoData &&
          other.id == this.id &&
          other.json == this.json &&
          other.generadoEn == this.generadoEn);
}

class CacheDatosCampoCompanion extends UpdateCompanion<CacheDatosCampoData> {
  final Value<int> id;
  final Value<String> json;
  final Value<DateTime> generadoEn;
  const CacheDatosCampoCompanion({
    this.id = const Value.absent(),
    this.json = const Value.absent(),
    this.generadoEn = const Value.absent(),
  });
  CacheDatosCampoCompanion.insert({
    this.id = const Value.absent(),
    required String json,
    required DateTime generadoEn,
  }) : json = Value(json),
       generadoEn = Value(generadoEn);
  static Insertable<CacheDatosCampoData> custom({
    Expression<int>? id,
    Expression<String>? json,
    Expression<DateTime>? generadoEn,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (json != null) 'json': json,
      if (generadoEn != null) 'generado_en': generadoEn,
    });
  }

  CacheDatosCampoCompanion copyWith({
    Value<int>? id,
    Value<String>? json,
    Value<DateTime>? generadoEn,
  }) {
    return CacheDatosCampoCompanion(
      id: id ?? this.id,
      json: json ?? this.json,
      generadoEn: generadoEn ?? this.generadoEn,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (json.present) {
      map['json'] = Variable<String>(json.value);
    }
    if (generadoEn.present) {
      map['generado_en'] = Variable<DateTime>(generadoEn.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CacheDatosCampoCompanion(')
          ..write('id: $id, ')
          ..write('json: $json, ')
          ..write('generadoEn: $generadoEn')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $ColaSalidaTable colaSalida = $ColaSalidaTable(this);
  late final $CacheDatosCampoTable cacheDatosCampo = $CacheDatosCampoTable(
    this,
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    colaSalida,
    cacheDatosCampo,
  ];
}

typedef $$ColaSalidaTableCreateCompanionBuilder = ColaSalidaCompanion Function({
  required String clientId,
  required String tipo,
  required String payload,
  required DateTime capturadoEn,
  Value<String> estado,
  Value<int> intentos,
  Value<String?> ultimoError,
  Value<DateTime?> avisadoEn,
  Value<DateTime?> ultimoRechazoEn,
  Value<DateTime?> enviandoDesde,
  Value<DateTime> creadoEn,
  Value<int> rowid,
});
typedef $$ColaSalidaTableUpdateCompanionBuilder = ColaSalidaCompanion Function({
  Value<String> clientId,
  Value<String> tipo,
  Value<String> payload,
  Value<DateTime> capturadoEn,
  Value<String> estado,
  Value<int> intentos,
  Value<String?> ultimoError,
  Value<DateTime?> avisadoEn,
  Value<DateTime?> ultimoRechazoEn,
  Value<DateTime?> enviandoDesde,
  Value<DateTime> creadoEn,
  Value<int> rowid,
});

class $$ColaSalidaTableFilterComposer
    extends Composer<_$AppDatabase, $ColaSalidaTable> {
  $$ColaSalidaTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get clientId => $composableBuilder(
    column: $table.clientId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get tipo => $composableBuilder(
    column: $table.tipo,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get capturadoEn => $composableBuilder(
    column: $table.capturadoEn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get estado => $composableBuilder(
    column: $table.estado,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get intentos => $composableBuilder(
    column: $table.intentos,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ultimoError => $composableBuilder(
    column: $table.ultimoError,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get avisadoEn => $composableBuilder(
    column: $table.avisadoEn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get ultimoRechazoEn => $composableBuilder(
    column: $table.ultimoRechazoEn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get enviandoDesde => $composableBuilder(
    column: $table.enviandoDesde,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get creadoEn => $composableBuilder(
    column: $table.creadoEn,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ColaSalidaTableOrderingComposer
    extends Composer<_$AppDatabase, $ColaSalidaTable> {
  $$ColaSalidaTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get clientId => $composableBuilder(
    column: $table.clientId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get tipo => $composableBuilder(
    column: $table.tipo,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get capturadoEn => $composableBuilder(
    column: $table.capturadoEn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get estado => $composableBuilder(
    column: $table.estado,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get intentos => $composableBuilder(
    column: $table.intentos,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ultimoError => $composableBuilder(
    column: $table.ultimoError,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get avisadoEn => $composableBuilder(
    column: $table.avisadoEn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get ultimoRechazoEn => $composableBuilder(
    column: $table.ultimoRechazoEn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get enviandoDesde => $composableBuilder(
    column: $table.enviandoDesde,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get creadoEn => $composableBuilder(
    column: $table.creadoEn,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ColaSalidaTableAnnotationComposer
    extends Composer<_$AppDatabase, $ColaSalidaTable> {
  $$ColaSalidaTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get clientId =>
      $composableBuilder(column: $table.clientId, builder: (column) => column);

  GeneratedColumn<String> get tipo =>
      $composableBuilder(column: $table.tipo, builder: (column) => column);

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumn<DateTime> get capturadoEn => $composableBuilder(
    column: $table.capturadoEn,
    builder: (column) => column,
  );

  GeneratedColumn<String> get estado =>
      $composableBuilder(column: $table.estado, builder: (column) => column);

  GeneratedColumn<int> get intentos =>
      $composableBuilder(column: $table.intentos, builder: (column) => column);

  GeneratedColumn<String> get ultimoError => $composableBuilder(
    column: $table.ultimoError,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get avisadoEn =>
      $composableBuilder(column: $table.avisadoEn, builder: (column) => column);

  GeneratedColumn<DateTime> get ultimoRechazoEn => $composableBuilder(
    column: $table.ultimoRechazoEn,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get enviandoDesde => $composableBuilder(
    column: $table.enviandoDesde,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get creadoEn =>
      $composableBuilder(column: $table.creadoEn, builder: (column) => column);
}

class $$ColaSalidaTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ColaSalidaTable,
          ColaSalidaData,
          $$ColaSalidaTableFilterComposer,
          $$ColaSalidaTableOrderingComposer,
          $$ColaSalidaTableAnnotationComposer,
          $$ColaSalidaTableCreateCompanionBuilder,
          $$ColaSalidaTableUpdateCompanionBuilder,
          (
            ColaSalidaData,
            BaseReferences<_$AppDatabase, $ColaSalidaTable, ColaSalidaData>,
          ),
          ColaSalidaData,
          PrefetchHooks Function()
        > {
  $$ColaSalidaTableTableManager(_$AppDatabase db, $ColaSalidaTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ColaSalidaTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ColaSalidaTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ColaSalidaTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> clientId = const Value.absent(),
                Value<String> tipo = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<DateTime> capturadoEn = const Value.absent(),
                Value<String> estado = const Value.absent(),
                Value<int> intentos = const Value.absent(),
                Value<String?> ultimoError = const Value.absent(),
                Value<DateTime?> avisadoEn = const Value.absent(),
                Value<DateTime?> ultimoRechazoEn = const Value.absent(),
                Value<DateTime?> enviandoDesde = const Value.absent(),
                Value<DateTime> creadoEn = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ColaSalidaCompanion(
                clientId: clientId,
                tipo: tipo,
                payload: payload,
                capturadoEn: capturadoEn,
                estado: estado,
                intentos: intentos,
                ultimoError: ultimoError,
                avisadoEn: avisadoEn,
                ultimoRechazoEn: ultimoRechazoEn,
                enviandoDesde: enviandoDesde,
                creadoEn: creadoEn,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String clientId,
                required String tipo,
                required String payload,
                required DateTime capturadoEn,
                Value<String> estado = const Value.absent(),
                Value<int> intentos = const Value.absent(),
                Value<String?> ultimoError = const Value.absent(),
                Value<DateTime?> avisadoEn = const Value.absent(),
                Value<DateTime?> ultimoRechazoEn = const Value.absent(),
                Value<DateTime?> enviandoDesde = const Value.absent(),
                Value<DateTime> creadoEn = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ColaSalidaCompanion.insert(
                clientId: clientId,
                tipo: tipo,
                payload: payload,
                capturadoEn: capturadoEn,
                estado: estado,
                intentos: intentos,
                ultimoError: ultimoError,
                avisadoEn: avisadoEn,
                ultimoRechazoEn: ultimoRechazoEn,
                enviandoDesde: enviandoDesde,
                creadoEn: creadoEn,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ColaSalidaTable, ColaSalidaData>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $ColaSalidaTable,
                    ColaSalidaData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ColaSalidaTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ColaSalidaTable,
      ColaSalidaData,
      $$ColaSalidaTableFilterComposer,
      $$ColaSalidaTableOrderingComposer,
      $$ColaSalidaTableAnnotationComposer,
      $$ColaSalidaTableCreateCompanionBuilder,
      $$ColaSalidaTableUpdateCompanionBuilder,
      (
        ColaSalidaData,
        BaseReferences<_$AppDatabase, $ColaSalidaTable, ColaSalidaData>,
      ),
      ColaSalidaData,
      PrefetchHooks Function()
    >;
typedef $$CacheDatosCampoTableCreateCompanionBuilder =
    CacheDatosCampoCompanion Function({
      Value<int> id,
      required String json,
      required DateTime generadoEn,
    });
typedef $$CacheDatosCampoTableUpdateCompanionBuilder =
    CacheDatosCampoCompanion Function({
      Value<int> id,
      Value<String> json,
      Value<DateTime> generadoEn,
    });

class $$CacheDatosCampoTableFilterComposer
    extends Composer<_$AppDatabase, $CacheDatosCampoTable> {
  $$CacheDatosCampoTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get json => $composableBuilder(
    column: $table.json,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get generadoEn => $composableBuilder(
    column: $table.generadoEn,
    builder: (column) => ColumnFilters(column),
  );
}

class $$CacheDatosCampoTableOrderingComposer
    extends Composer<_$AppDatabase, $CacheDatosCampoTable> {
  $$CacheDatosCampoTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get json => $composableBuilder(
    column: $table.json,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get generadoEn => $composableBuilder(
    column: $table.generadoEn,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CacheDatosCampoTableAnnotationComposer
    extends Composer<_$AppDatabase, $CacheDatosCampoTable> {
  $$CacheDatosCampoTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get json =>
      $composableBuilder(column: $table.json, builder: (column) => column);

  GeneratedColumn<DateTime> get generadoEn => $composableBuilder(
    column: $table.generadoEn,
    builder: (column) => column,
  );
}

class $$CacheDatosCampoTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CacheDatosCampoTable,
          CacheDatosCampoData,
          $$CacheDatosCampoTableFilterComposer,
          $$CacheDatosCampoTableOrderingComposer,
          $$CacheDatosCampoTableAnnotationComposer,
          $$CacheDatosCampoTableCreateCompanionBuilder,
          $$CacheDatosCampoTableUpdateCompanionBuilder,
          (
            CacheDatosCampoData,
            BaseReferences<
              _$AppDatabase,
              $CacheDatosCampoTable,
              CacheDatosCampoData
            >,
          ),
          CacheDatosCampoData,
          PrefetchHooks Function()
        > {
  $$CacheDatosCampoTableTableManager(
    _$AppDatabase db,
    $CacheDatosCampoTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CacheDatosCampoTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CacheDatosCampoTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CacheDatosCampoTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> json = const Value.absent(),
                Value<DateTime> generadoEn = const Value.absent(),
              }) => CacheDatosCampoCompanion(
                id: id,
                json: json,
                generadoEn: generadoEn,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String json,
                required DateTime generadoEn,
              }) => CacheDatosCampoCompanion.insert(
                id: id,
                json: json,
                generadoEn: generadoEn,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CacheDatosCampoTable, CacheDatosCampoData>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $CacheDatosCampoTable,
                    CacheDatosCampoData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$CacheDatosCampoTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CacheDatosCampoTable,
      CacheDatosCampoData,
      $$CacheDatosCampoTableFilterComposer,
      $$CacheDatosCampoTableOrderingComposer,
      $$CacheDatosCampoTableAnnotationComposer,
      $$CacheDatosCampoTableCreateCompanionBuilder,
      $$CacheDatosCampoTableUpdateCompanionBuilder,
      (
        CacheDatosCampoData,
        BaseReferences<
          _$AppDatabase,
          $CacheDatosCampoTable,
          CacheDatosCampoData
        >,
      ),
      CacheDatosCampoData,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$ColaSalidaTableTableManager get colaSalida =>
      $$ColaSalidaTableTableManager(_db, _db.colaSalida);
  $$CacheDatosCampoTableTableManager get cacheDatosCampo =>
      $$CacheDatosCampoTableTableManager(_db, _db.cacheDatosCampo);
}
