import 'package:flutter_test/flutter_test.dart';
import 'package:pilot_diarium/core/currency_and_audit.dart';
import 'package:pilot_diarium/core/flight_time.dart';
import 'package:pilot_diarium/crypto/audit_chain_service.dart';
import 'package:pilot_diarium/helper/import_helper.dart';

void main() {
  group('Phase 1: Exact Time, Currency, Audit & Hash Chain', () {
    test('Parses LogTen H:MM and decimal strings without corruption', () {
      expect(FlightTime.parseToMinutes('1:30'), 90);
      expect(FlightTime.parseToMinutes('1.5'), 90);
      expect(FlightTime.parseToMinutes('0:45'), 45);
    });

    test('Eliminates 10 x 62-minute rounding drift under exact-minute policy',
        () {
      final legs = List.filled(10, 62); // 620 total minutes = 10h 20m
      expect(
        FlightTime.formatTotalDecimal(
          legs,
          policy: RoundingPolicy.sumPerFlightTenths,
        ),
        '10.0',
      );
      expect(
        FlightTime.formatTotalDecimal(
          legs,
          policy: RoundingPolicy.sumExactMinutesThenRound,
        ),
        '10.3',
      );
    });

    test('FAA 14 CFR 61.57(c)-(d) exact 6-calendar-month IFR & grace window',
        () {
      final flights = [
        {'date': '2026-06-05', 'approachCount': 6, 'holds': 1},
      ];

      expect(
        RegulatoryEngine.evaluateFaaIfrCurrency(
          flights,
          asOf: DateTime.utc(2026, 12, 31),
        ).status,
        IfrStatus.current,
      );
      expect(
        RegulatoryEngine.evaluateFaaIfrCurrency(
          flights,
          asOf: DateTime.utc(2027, 1, 1),
        ).status,
        IfrStatus.gracePeriod,
      );
      expect(
        RegulatoryEngine.evaluateFaaIfrCurrency(
          flights,
          asOf: DateTime.utc(2027, 6, 30),
        ).status,
        IfrStatus.gracePeriod,
      );
      expect(
        RegulatoryEngine.evaluateFaaIfrCurrency(
          flights,
          asOf: DateTime.utc(2027, 7, 1),
        ).status,
        IfrStatus.ipcRequired,
      );
    });

    test('SHA-256 hash chain detects single-digit tampering', () {
      final e1 = AuditChainService.buildNextEntry(
        prevHash: AuditChainService.genesisHash,
        payload: {'id': 1, 'totalTimeMin': 90},
      );
      final e2 = AuditChainService.buildNextEntry(
        prevHash: e1.eventHash,
        payload: {'id': 2, 'totalTimeMin': 120},
      );

      final validRows = [
        {
          'seqNo': 1,
          'prevHash': AuditChainService.genesisHash,
          'payloadCanonicalJson': e1.canonicalJson,
          'eventHash': e1.eventHash,
        },
        {
          'seqNo': 2,
          'prevHash': e1.eventHash,
          'payloadCanonicalJson': e2.canonicalJson,
          'eventHash': e2.eventHash,
        },
      ];
      expect(AuditChainService.verifyChain(validRows).isValid, isTrue);

      // Tamper with row 1 canonical JSON
      final tampered = [
        {
          'seqNo': 1,
          'prevHash': AuditChainService.genesisHash,
          'payloadCanonicalJson': e1.canonicalJson.replaceFirst('90', '96'),
          'eventHash': e1.eventHash,
        },
        validRows[1],
      ];
      final check = AuditChainService.verifyChain(tampered);
      expect(check.isValid, isFalse);
      expect(check.brokenAtSeq, 1);
      expect(check.reason, 'PAYLOAD_TAMPERED');
    });
  });

  group('Phase 2: Universal Migration Triad', () {
    test(
        'MyFlightbook CSV maps all core columns, Route split, and custom props',
        () async {
      const mfbCsv =
          'Date,Flight ID,Tail Number,Model,Route,Total Flight Time,PIC,X-Country,IMC,Night,FS Day Landings,FS Night Landings,Approaches,Hold,Approach Name(s),Safety-Pilot Name,Comments\n'
          '12/15/2026,99421,N172SP,C172,TJIG TJBQ TJSJ,2.3,2.3,2.3,0.8,0.5,1,1,2,1,"ILS 08 TJSJ, RNAV 08 TJBQ",Capt. Rivera,"Line 1\nLine 2 debrief"';

      final preview = await ImportHelper.analyzeImport(
        mfbCsv,
        fileName: 'myflightbook.csv',
        checkDatabaseDuplicates: false,
      );

      expect(preview.sourceFormat, ImportSourceFormat.myFlightbook);
      expect(preview.flights.length, 1);

      final entry = preview.flights.first;
      expect(entry.externalSourceId, '99421');
      expect(entry.flight.departure, 'TJIG');
      expect(entry.flight.route, 'TJBQ');
      expect(entry.flight.arrival, 'TJSJ');
      expect(entry.totalTimeMin, 138);
      expect(entry.flight.actualInstrument, 0.8);
      expect(entry.flight.crossCountry, 2.3);
      expect(entry.flight.dayLandings, 1);
      expect(entry.flight.nightLandings, 1);
      expect(entry.flight.holds, 1);
      expect(entry.flight.approach1, 'ILS 08 TJSJ');
      expect(entry.flight.approach2, 'RNAV 08 TJBQ');
      expect(entry.extraFields['Safety-Pilot Name'], 'Capt. Rivera');
      expect(entry.flight.remarks, contains('Line 2 debrief'));
    });

    test('ForeFlight two-table CSV injects Aircraft flags & unpacks approaches',
        () async {
      const ffCsv = '''
ForeFlight Logbook Import
Aircraft Table
AircraftID,TypeCode,EngineType,Category/Class,Complex,HighPerformance,TechnicallyAdvanced
N900PA,PA44,Piston,Airplane Multi-Engine Land,true,false,true

Flights Table
Date,AircraftID,From,To,TotalTime,PIC,DayLandingsFullStop,Approach1,Holds
2026-11-10,N900PA,TJSJ,TNCM,1.5,1.5,1,1;ILS;10;TNCM;vectors,1
''';

      final preview = await ImportHelper.analyzeImport(
        ffCsv,
        fileName: 'foreflight.csv',
        checkDatabaseDuplicates: false,
      );

      expect(preview.sourceFormat, ImportSourceFormat.foreFlight);
      expect(preview.aircraft.length, 1);
      expect(preview.flights.length, 1);

      final f = preview.flights.first.flight;
      expect(f.aircraftType, 'PA44');
      expect(f.aircraftClass, 'AMEL (Airplane Multi-Engine Land)');
      expect(f.isComplex, isTrue);
      expect(f.isTAA, isTrue);
      expect(f.approach1, 'ILS 10 TNCM');
    });

    test(
        'LogTen Pro Tab file parses H:MM times without turning 1:30 into 130.0',
        () async {
      const ltTsv =
          'flight_flightDate\taircraft_aircraftID\taircraftType_type\tflight_from\tflight_to\tflight_totalTime\tflight_pic\tflight_night\n'
          '2026-10-01\tN738AA\tB738\tTJSJ\tKMIA\t2:45\t2:45\t1:05\n';

      final preview = await ImportHelper.analyzeImport(
        ltTsv,
        fileName: 'logten_export.txt',
        checkDatabaseDuplicates: false,
      );

      expect(preview.sourceFormat, ImportSourceFormat.logTenPro);
      expect(preview.flights.length, 1);
      expect(preview.flights.first.totalTimeMin, 165); // 2h 45m
      expect(preview.flights.first.flight.totalTime, 2.8);
      expect(preview.flights.first.nightMin, 65);
    });
  });
}
