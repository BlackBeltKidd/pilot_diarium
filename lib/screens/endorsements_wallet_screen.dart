import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:signature/signature.dart';
import '../crypto/ed25519_signer.dart';
import '../database/database_helper.dart';

typedef EndorsementRow = Map<String, dynamic>;
typedef EndorsementList = List<EndorsementRow>;
typedef TemplateGroup = Map<String, String>;
typedef EndorsementCatalog = Map<String, TemplateGroup>;
typedef ControllerLookup = Map<String, TextEditingController>;

class EndorsementsWalletScreen extends StatefulWidget {
  const EndorsementsWalletScreen({super.key});

  @override
  State<EndorsementsWalletScreen> createState() =>
      _EndorsementsWalletScreenState();
}

class _EndorsementsWalletScreenState extends State<EndorsementsWalletScreen> {
  EndorsementList _endorsements = [];
  bool _isLoading = true;

  // --- GROUPED FAA ENDORSEMENTS (AC 61-65K) ---
  final EndorsementCatalog _endorsementCategories = {
    'Prerequisites & Retesting': {
      'Prerequisites for practical test (61.39)':
          'I certify that [First name, MI, Last name] has received and logged training time within 2 calendar months preceding the month of application in preparation for the practical test and is prepared for the required practical test for the issuance of [name of test] certificate.',
      'Review of deficiencies (Knowledge Test)':
          'I certify that [First name, MI, Last name] has demonstrated satisfactory knowledge of the subject areas in which they were deficient on the [name of test] airman knowledge test.',
      'Retesting after failure':
          'I certify that [First name, MI, Last name] has received the additional flight training as required by 14 CFR § 61.49. I have determined that they are proficient to pass the [name of test] practical test.',
    },
    'TSA Security': {
      'TSA Citizenship Endorsement':
          'I certify that [First name, MI, Last name] has presented to me a [type of document] (Control/Sequential Number: [Control Number, if any]) establishing that [First name, MI, Last name] is a U.S. citizen or national in accordance with 49 CFR § 1552.3(h).',
    },
    'Student Pilot': {
      'Pre-solo aeronautical knowledge':
          'I certify that [First name, MI, Last name] has satisfactorily completed the pre-solo knowledge test of 14 CFR § 61.87(b) for the [M/M] aircraft.',
      'Pre-solo flight training':
          'I certify that [First name, MI, Last name] has received and logged pre-solo flight training for the maneuvers and procedures that are appropriate to the [M/M] aircraft. I have determined they have demonstrated satisfactory proficiency and safety on the maneuvers and procedures required by 14 CFR § 61.87 in this or similar make and model of aircraft to be flown.',
      'Pre-solo flight training at night':
          'I certify that [First name, MI, Last name] has received flight training at night on night flying procedures that include takeoffs, approaches, landings, and go-arounds at night at the [airport name] airport where the solo flight will be conducted. This endorsement expires 90 calendar days from the date the flight training at night was received. [List any applicable conditions or limitations.]',
      'Solo flight (first 90-day period)':
          'I certify that [First name, MI, Last name] has received the required training to qualify for solo flying. I have determined they meet the applicable requirements of 14 CFR § 61.87(n) and are proficient to make solo flights in a [M/M] aircraft.',
      'Solo flight (additional 90-day period)':
          'I certify that [First name, MI, Last name] has received the required training to qualify for solo flying. I have determined they meet the applicable requirements of 14 CFR § 61.87(p) and are proficient to make solo flights in a [M/M] aircraft. [List any applicable conditions or limitations.]',
      'Solo takeoffs and landings at another airport':
          'I certify that [First name, MI, Last name] has received the required training of 14 CFR § 61.93(b)(1). I have determined that they are proficient to practice solo takeoffs and landings at [airport name] airport. The takeoffs and landings at [airport name] are subject to the following conditions: [List conditions].',
      'Solo cross-country flight training':
          'I certify that [First name, MI, Last name] has received the required solo cross-country training. I find they have met the applicable requirements of 14 CFR § 61.93, and are proficient to make solo cross-country flights in a [M/M] aircraft. [List any applicable conditions or limitations.]',
      'Solo cross-country flight (Route specific)':
          'I have reviewed the cross-country planning of [First name, MI, Last name]. I find the planning and preparation to be correct to make the solo flight from [departure airport] to [destination airport] via [route of flight] with landings at [names of airports] in a [M/M] aircraft on [date]. [List any applicable conditions or limitations.]',
      'Solo flight in Class B airspace':
          'I certify that [First name, MI, Last name] has received the required training of 14 CFR § 61.95(a). I have determined they are proficient to conduct solo flights in [name of Class B] airspace. [List any applicable conditions or limitations.]',
      'Solo flight to/from an airport in Class B':
          'I certify that [First name, MI, Last name] has received the required training of 14 CFR § 61.95(b)(1). I have determined that they are proficient to conduct solo flight operations at [name of airport] airport. [List any applicable conditions or limitations.]',
    },
    'Sport & Recreational Solo': {
      'Solo flight in Class B, C, and D airspace':
          'I certify that [First name, MI, Last name] has received the required training of 14 CFR § 61.94(a). I have determined they are proficient to conduct solo flights in [name of Class B, C, or D] airspace and authorized to operate to, from, through, and at [name of airport]. [List any applicable conditions or limitations.]',
      'Solo flight at towered airport':
          'I certify that [First name, MI, Last name] has received the required training of 14 CFR § 61.94(a)(1). I have determined that they are proficient to conduct solo flight operations at [name of airport located in Class B, C, or D airspace or an airport having an operational control tower]. [List any applicable conditions or limitations.]',
    },
    'Sport Pilot': {
      'Passing a sport pilot practical test':
          'I certify that [First name, MI, Last name] has met the requirements of 14 CFR §§ 61.309, 61.311, and 61.313, and I have determined them proficient to act as pilot in command of [category and class of] aircraft.',
      'Passing a sport pilot practical test (Simplified)':
          'I certify that [First name, MI, Last name] has successfully completed the practical test in [category/class/model] with simplified flight controls designation and is authorized to act as pilot in command in [aircraft category/class] limited to [aircraft model] with simplified flight controls designation.',
      'Class B, C, or D airspace (Sport)':
          'I certify that [First name, MI, Last name] has received the required training of 14 CFR § 61.325. I have determined they are proficient to conduct operations in Class B, C, or D airspace; at an airport located in Class B, C, or D airspace; or to, from, through, or at an airport having an operational control tower.',
      'Aircraft VH less than or equal to 87 KCAS':
          'I certify that [First name, MI, Last name] has received the required training in accordance with 14 CFR § 61.327(a) in a [M/M] aircraft. I have determined them proficient to act as pilot in command of an aircraft that has a VH less than or equal to 87 KCAS.',
      'Aircraft VH greater than 87 KCAS':
          'I certify that [First name, MI, Last name] has received the required training in accordance with 14 CFR § 61.327(b) in a [M/M] aircraft. I have determined them proficient to act as pilot in command of an aircraft that has a VH greater than 87 KCAS.',
      'Flight training at night (Sport)':
          'I certify that [First Name, MI, Last Name], [grade of pilot certificate], [certificate number], has received the required training at night in a [category and class] aircraft. I have determined they meet all of the requirements of 14 CFR § 61.329(a) and are proficient to operate as a sport pilot at night.',
      'To act as PIC in aircraft with retractable gear (Sport)':
          'I certify that [First Name, MI, Last Name], [certificate number], has received the required training of 14 CFR § 61.331(a) in an aircraft with retractable landing gear. I have determined that they are proficient in the operation of an aircraft with retractable landing gear when exercising their sport pilot privileges.',
      'To act as PIC in airplane with controllable pitch prop (Sport)':
          'I certify that [First Name, MI, Last Name], [certificate number], has received the required training of 14 CFR § 61.331(b) in an airplane with a controllable pitch propeller. I have determined that they are proficient in the operation of an airplane with a controllable pitch propeller when exercising their sport pilot privileges.',
    },
    'Recreational Pilot': {
      'Aeronautical knowledge test (Recreational)':
          'I certify that [First name, MI, Last name] has received the required training of 14 CFR § 61.97(b). I have determined that they are prepared for the [name of] knowledge test.',
      'Flight proficiency/practical test (Recreational)':
          'I certify that [First name, MI, Last name] has received the required training of 14 CFR §§ 61.98(b) and 61.99. I have determined that they are prepared for the [name of] practical test.',
      'Recreational pilot to operate within 50 NM':
          'I certify that [First name, MI, Last name] has received the required training of 14 CFR § 61.101(b). I have determined that they are competent to operate at the [name of airport].',
      'Recreational pilot to act as PIC exceeding 50 NM':
          'I certify that [First name, MI, Last name] has received the required cross-country training of 14 CFR § 61.101(c). I have determined that they are proficient in cross-country flying of 14 CFR part 61 subpart E.',
      'Recreational pilot recurrent training':
          'I certify that [First name, MI, Last name] has received the required 180-day recurrent training of 14 CFR § 61.101(g) in a [M/M] aircraft. I have determined them proficient to act as pilot in command of that aircraft.',
      'Recreational pilot to conduct solo flights for additional cert':
          'I certify that [First name, MI, Last name] has received the required training of 14 CFR § 61.87 in a [M/M] aircraft. I have determined they are prepared to conduct a solo flight on [date] under the following conditions: [List all conditions which require endorsement].',
      'Class B, C, or D airspace (Recreational)':
          'I certify that [First name, MI, Last name] has received the required training of 14 CFR § 61.101(d). I have determined they are proficient to conduct operations in Class B, C, or D airspace; at an airport located in Class B, C, or D airspace; or to, from, through, or at an airport having an operational control tower.',
    },
    'Private Pilot': {
      'Private Pilot knowledge test':
          'I certify that [First name, MI, Last name] has received the required training in accordance with 14 CFR § 61.105. I have determined they are prepared for the Private Pilot knowledge test.',
      'Private Pilot practical test':
          'I certify that [First name, MI, Last name] has received the required training in accordance with 14 CFR §§ 61.107 and 61.109. I have determined they are prepared for the Private Pilot practical test.',
    },
    'Commercial Pilot': {
      'Commercial Pilot knowledge test':
          'I certify that [First name, MI, Last name] has received the required training of 14 CFR § 61.125. I have determined that they are prepared for the Commercial Pilot knowledge test.',
      'Commercial Pilot practical test':
          'I certify that [First name, MI, Last name] has received the required training of 14 CFR §§ 61.127 and 61.129. I have determined that they are prepared for the Commercial Pilot practical test.',
    },
    'Instrument Rating': {
      'Instrument Rating knowledge test':
          'I certify that [First name, MI, Last name] has received the required training of 14 CFR § 61.65(b). I have determined that they are prepared for the Instrument–[airplane, helicopter, or powered-lift] knowledge test.',
      'Instrument Rating practical test':
          'I certify that [First name, MI, Last name] has received the required training of 14 CFR § 61.65(c) and (d). I have determined they are prepared for the Instrument–[airplane, helicopter, or powered-lift] practical test.',
      'Prerequisites for instrument practical tests':
          'I certify that [First name, MI, Last name] has received and logged the required flight time/training of 14 CFR § 61.39(a) in preparation for the practical test within 2 calendar months preceding the date of the test and has satisfactory knowledge of the subject areas in which they were shown to be deficient by the FAA Airman Knowledge Test Report. I have determined they are prepared for the Instrument–[airplane, helicopter, or powered-lift] practical test.',
    },
    'Flight Instructor (CFI/CFII)': {
      'Fundamentals of instructing knowledge test':
          'I certify that [First name, MI, Last name] has received the required fundamentals of instruction training of 14 CFR § 61.185(a)(1). I have determined that they are prepared for the Fundamentals of Instructing knowledge test.',
      'Flight instructor aeronautical knowledge test':
          'I certify that [First name, MI, Last name] has received the required training of 14 CFR § 61.185(a)[(2) or (3) (as appropriate to the flight instructor rating sought)]. I have determined that they are prepared for the [name of] knowledge test.',
      'Flight instructor practical test':
          'I certify that [First name, MI, Last name] has received the required training of 14 CFR § 61.187(b). I have determined that they are prepared for the certificated flight instructor – [aircraft category and class] practical test.',
      'Flight instructor certificate with instrument rating/practical test':
          'I certify that [First name, MI, Last name] has received the required certificated flight instructor - instrument training of 14 CFR § 61.187(b)(7). I have determined they are prepared for the certificated flight instructor - instrument–[airplane, helicopter, or powered-lift] practical test.',
      'Spin training':
          'I certify that [First name, MI, Last name] has received the required training of 14 CFR § 61.183(i) in [an airplane, a glider]. I have determined that they are competent and possess instructional proficiency in stall awareness, spin entry, spins, and spin recovery procedures.',
      'Helicopter Touchdown Autorotation':
          'I certify that [First name, MI, Last name] has received training in straight-in autorotations in a single engine helicopter and autorotation with turns in a single engine helicopter to include touchdown. I have determined that they are competent in instructional knowledge relating to the elements, common errors, performance, and correction of common errors related to straight-in autorotations in a single engine helicopter and autorotation with turns in a single engine helicopter.',
    },
    'Flight Instructor (Sport)': {
      'Fundamentals of instructing knowledge test (Sport)':
          'I certify that [First name, MI, Last name] has received the required training in accordance with 14 CFR § 61.405(a)(1). I have determined that they are prepared for the Fundamentals of Instructing knowledge test.',
      'Sport pilot flight instructor aeronautical knowledge test':
          'I certify that [First name, MI, Last name] has received the required training of 14 CFR § 61.405(a)(2). I have determined that they are prepared for the [name of the knowledge test].',
      'Flight instructor with sport pilot rating proficiency check':
          'I certify that [First name, MI, Last name] has received the required training in accordance with 14 CFR §§ 61.409 and 61.419 and have determined that they are prepared for a proficiency check for the flight instructor with a sport pilot rating in a [aircraft category and class].',
      'Flight instructor with sport pilot rating proficiency check completion':
          'I certify that [First name, MI, Last name] has successfully completed a proficiency check in accordance with 14 CFR §§ 61.409 and 61.419. I have determined that they are proficient and authorized for the additional [aircraft category and class] flight instructor privilege.',
      'Flight instructor with sport pilot rating practical test':
          'I certify that [First name, MI, Last name] has received the required training of 14 CFR § 61.409 and met the aeronautical experience requirements of 14 CFR § 61.411. I have determined that they are prepared for the flight instructor with a sport pilot rating practical test in a [aircraft category and class].',
      'Flight instructor with sport pilot rating practical test completion':
          'I certify that [First name, MI, Last name] has met the requirements in accordance with 14 CFR §§ 61.409 and 61.411 and successfully completed the practical test. I have determined that they are proficient and authorized for the [aircraft category and class] flight instructor privilege.',
      'Sport pilot instructor to train flight by reference to instruments':
          'I certify that I have given [First name, MI, Last name] 3 hours of flight training and 1 hour of ground instruction specific to providing flight training on control and maneuvering an airplane solely by reference to the instruments in accordance with 14 CFR § 61.412. I have determined that they are proficient and authorized to provide training on control and maneuvering an airplane solely by reference to the flight instruments to this instructor’s sport pilot candidate, who intends to operate an aircraft with a VH greater than 87 KCAS on a cross-country flight.',
      'Spin training (Sport)':
          'I certify that [First name, MI, Last name] has received the required training of 14 CFR § 61.405(b)(1)(ii). I have determined that they are competent and possess instructional proficiency in stall awareness, spin entry, spins, and spin recovery procedures.',
    },
    'Recency & Checks': {
      'Completion of a flight review':
          'I certify that [First name, MI, Last name], [grade of pilot certificate], [certificate number], has satisfactorily completed a flight review of 14 CFR § 61.56(a) on [date].',
      'Completion of FAA-sponsored Pilot Proficiency Program (WINGS)':
          'I certify that [First name, MI, Last name], [grade of pilot certificate], [certificate number], has satisfactorily completed Level: [Basic/Advanced/Master, as appropriate], PHASE NO. [..] OF A WINGS PROGRAM ON [DATE].',
      'Completion of an instrument proficiency check (IPC)':
          'I certify that [First name, MI, Last name], [grade of pilot certificate], [certificate number], has satisfactorily completed the instrument proficiency check of 14 CFR § 61.57(d) in a [M/M] aircraft on [date].',
    },
    'Aircraft Characteristics': {
      'To act as PIC in a complex airplane':
          'I certify that [First name, MI, Last name], [grade of pilot certificate], [certificate number], has received the required training of 14 CFR § 61.31(e) in a [M/M] complex airplane. I have determined that they are proficient in the operation and systems of a complex airplane.',
      'To act as PIC in a high-performance airplane':
          'I certify that [First name, MI, Last name], [grade of pilot certificate], [certificate number], has received the required training of 14 CFR § 61.31(f) in a [M/M] high-performance airplane. I have determined that they are proficient in the operation and systems of a high-performance airplane.',
      'To act as PIC in a pressurized aircraft':
          'I certify that [First name, MI, Last name], [grade of pilot certificate], [certificate number], has received the required training of 14 CFR § 61.31(g) in a [M/M] pressurized aircraft. I have determined that they are proficient in the operation and systems of a pressurized aircraft.',
      'To act as PIC in a tailwheel airplane':
          'I certify that [First name, MI, Last name], [grade of pilot certificate], [certificate number], has received the required training of 14 CFR § 61.31(i) in a [M/M] of tailwheel airplane. I have determined that they are proficient in the operation of a tailwheel airplane.',
      'To act as PIC in solo operations without category/class rating':
          'I certify that [First name, MI, Last name] has received the training as required by 14 CFR § 61.31(d)(2) to serve as a pilot in command in a [specific category and class] of aircraft. I have determined that they are prepared to solo that [M/M] aircraft. Limitations: [optional].',
    },
    'Additional Category/Class': {
      'Additional aircraft category or class rating (other than ATP)':
          'I certify that [First name, MI, Last name], [grade of pilot certificate], [certificate number], has received the required training for an additional [aircraft category/class rating]. I have determined that they are prepared for the [name of] practical test for the addition of a [name of specific aircraft category/class/type] type rating.',
      'Type rating only, already holds category/class (other than ATP)':
          'I certify that [First name, MI, Last name] has received the required training of 14 CFR § 61.63(d)(2) for an addition of a [name of] type rating.',
      'Type rating concurrently with category/class rating (other than ATP)':
          'I certify that [First name, MI, Last name] has received the required training of 14 CFR § 61.63(d)(2) for an addition of a [name of specific category/class/type] type rating. I have determined that they are prepared for the [name of] practical test for the addition of a [name of specific aircraft category/class/type] type rating.',
      'Type rating only, already holds category/class (at ATP level)':
          'I certify that [First name, MI, Last name] has received the required training of 14 CFR § 61.157(b)(2) for an addition of a [name of] type rating.',
      'Type rating concurrently with category/class rating (at ATP level)':
          'I certify that [First name, MI, Last name] has received the required training of 14 CFR § 61.157(b)(2) for an addition of a [name of the specific category/class/type] type rating.',
    },
    'Glider & Ultralight': {
      'Launch procedures for operating a glider':
          'I certify that [First name, MI, Last name], [grade of pilot certificate], [certificate number], has received the required training in a glider [M/M] for [ground-tow, aerotow, self-launch] procedure. I have determined that they are proficient in [ground-tow, aerotow, self-launch] procedure.',
      'Glider and unpowered ultralight vehicle towing experience':
          'I certify that [First name, MI, Last name], [grade of pilot certificate], [certificate number], has accomplished at least three flights in an aircraft while towing [a glider or unpowered ultralight vehicle, or while simulating towing flight procedures, as applicable].',
      'Glider and unpowered ultralight vehicle towing ground and flight':
          'I certify that [First name, MI, Last name], [grade of pilot certificate], [certificate number], has received the required ground and flight training in [a glider or unpowered ultralight vehicle, as applicable]. I have determined that they are proficient in the techniques and procedures essential to the safe towing of [gliders or unpowered vehicles, as applicable], including airspeed limitations, emergency procedures, signals used, and maximum angles of bank.',
      'Aeronautical experience credit—ultralight vehicles':
          'I certify that I have reviewed the records of [First name, MI, Last name], as required by 14 CFR § 61.52(c). I have determined that they may use [number of hours] aeronautical experience obtained in an ultralight vehicle to meet the requirements for [certificate/rating/privilege].',
    },
  };

  @override
  void initState() {
    super.initState();
    _initAndLoad();
  }

  Future<void> _initAndLoad() async {
    await DatabaseHelper.instance.ensureEndorsementsTableExists();
    _loadEndorsements();
  }

  Future<void> _loadEndorsements() async {
    final db = await DatabaseHelper.instance.database;
    final data = await db.query('endorsements', orderBy: 'id DESC');
    if (!mounted) return;
    setState(() {
      _endorsements = data;
      _isLoading = false;
    });
  }

  Future<void> _deleteEndorsement(int id) async {
    final db = await DatabaseHelper.instance.database;
    await db.delete('endorsements', where: 'id = ?', whereArgs: [id]);
    _loadEndorsements();
  }

  // --- SMART HELPERS ---

  String _findCategory(String title) {
    for (final entry in _endorsementCategories.entries) {
      if (entry.value.containsKey(title)) return entry.key;
    }
    if (title.startsWith('A.')) return 'Legacy Endorsement';
    return 'Other';
  }

  Color _getCategoryColor(String typeTitle) {
    final category = _findCategory(typeTitle);
    switch (category) {
      case 'Prerequisites & Retesting':
        return Colors.green;
      case 'TSA Security':
        return Colors.blueGrey;
      case 'Student Pilot':
        return Colors.green;
      case 'Sport & Recreational Solo':
        return Colors.green;
      case 'Sport Pilot':
        return Colors.blueAccent;
      case 'Flight Instructor (Sport)':
        return Colors.indigo;
      case 'Recreational Pilot':
        return Colors.teal;
      case 'Private Pilot':
        return Colors.blueAccent;
      case 'Commercial Pilot':
        return Colors.blueAccent;
      case 'Instrument Rating':
        return Colors.blueAccent;
      case 'Flight Instructor (CFI/CFII)':
        return Colors.indigo;
      case 'Recency & Checks':
        return Colors.purpleAccent;
      case 'Aircraft Characteristics':
        return Colors.orangeAccent;
      case 'Additional Category/Class':
        return Colors.orangeAccent;
      case 'Glider & Ultralight':
        return Colors.amber;
      default:
        return Colors.blueAccent;
    }
  }

  IconData _getCategoryIcon(String typeTitle) {
    final color = _getCategoryColor(typeTitle);
    if (color == Colors.green) return Icons.done_all;
    if (color == Colors.blueGrey) return Icons.verified;
    if (color == Colors.blueAccent) return Icons.airplane_ticket;
    if (color == Colors.indigo) return Icons.history_edu;
    if (color == Colors.orangeAccent) return Icons.flight_takeoff;
    if (color == Colors.purpleAccent) return Icons.update;
    if (color == Colors.amber) return Icons.filter_drama;
    return Icons.verified;
  }

  bool _isExpired(String typeTitle, String dateStr) {
    final lower = typeTitle.toLowerCase();
    final isNinetyDaySolo = typeTitle.startsWith('A.5') ||
        typeTitle.startsWith('A.6 ') ||
        typeTitle.startsWith('A.7 ') ||
        lower.contains('solo flight (first 90-day') ||
        lower.contains('solo flight (additional 90-day') ||
        lower.contains('pre-solo flight training at night');

    if (isNinetyDaySolo) {
      try {
        final sigDate = DateFormat('yyyy-MM-dd').parse(dateStr);
        return DateTime.now().difference(sigDate).inDays > 90;
      } catch (_) {
        return false;
      }
    }
    return false;
  }

  bool _hasDigitalSeal(EndorsementRow end) {
    return (end['ed25519SignatureB64']?.toString().isNotEmpty ?? false) &&
        (end['payloadSha256']?.toString().isNotEmpty ?? false);
  }

  Future<void> _showSealInspectionDialog(EndorsementRow end) async {
    final isValid = await Ed25519Signer.verifyEndorsement(
      endorsementFields: end,
      signedAtUtc: end['signedAtUtc']?.toString() ?? '',
      expectedPayloadSha256: end['payloadSha256']?.toString() ?? '',
      publicKeyHex: end['signerPublicKeyHex']?.toString() ?? '',
      signatureB64: end['ed25519SignatureB64']?.toString() ?? '',
    );

    if (!mounted) return;
    final hash = end['payloadSha256']?.toString() ?? '';
    final sealId = hash.length >= 12
        ? 'PD-${hash.substring(0, 12).toUpperCase()}'
        : 'PD-$hash';
    final signedAt = end['signedAtUtc']?.toString() ?? '';

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(
              isValid ? Icons.verified_user : Icons.gpp_bad,
              color: isValid ? Colors.green : Colors.redAccent,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                isValid ? 'Endorsement Verified' : 'Integrity Warning',
                style: const TextStyle(fontSize: 17),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isValid
                  ? 'This endorsement is digitally sealed and matches the exact text signed by the instructor (FAA AC 120-78B).'
                  : 'This endorsement text no longer matches its original digital seal.',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 14),
            Text(
              'Seal ID: $sealId',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            if (signedAt.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Sealed (UTC): ${signedAt.split('.').first}Z',
                style: const TextStyle(color: Colors.grey, fontSize: 12),
              ),
            ],
            if ((end['cfiReEndDate']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'CFI Recency End (89 FR 80020): ${end['cfiReEndDate']}',
                style: const TextStyle(color: Colors.grey, fontSize: 12),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  // --- PAPER SCANNER LOGIC ---
  Future<void> _scanPaperEndorsement() async {
    final picker = ImagePicker();
    final XFile? image = await picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 85,
    );

    if (image != null) {
      final dir = await getApplicationDocumentsDirectory();
      final newPath =
          '${dir.path}/end_scan_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final localImage = await File(image.path).copy(newPath);

      if (mounted) _showScannedDetailsDialog(localImage.path);
    }
  }

  void _showScannedDetailsDialog(String imagePath) {
    String selectedCategory = _endorsementCategories.keys.first;
    String selectedType = _endorsementCategories[selectedCategory]!.keys.first;
    final sigDate = DateTime.now();

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Save Scanned Endorsement'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: selectedCategory,
                    items: _endorsementCategories.keys
                        .map(
                          (k) => DropdownMenuItem(
                            value: k,
                            child: Text(
                              k,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      setDialogState(() {
                        selectedCategory = val!;
                        selectedType = _endorsementCategories[selectedCategory]!
                            .keys
                            .first;
                      });
                    },
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: selectedType,
                    items: _endorsementCategories[selectedCategory]!
                        .keys
                        .map(
                          (k) => DropdownMenuItem(
                            value: k,
                            child: Text(
                              k,
                              style: const TextStyle(fontSize: 12),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (val) =>
                        setDialogState(() => selectedType = val!),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    height: 150,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.blueAccent),
                    ),
                    child: Image.file(File(imagePath), fit: BoxFit.cover),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blueAccent,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () async {
                    final db = await DatabaseHelper.instance.database;
                    await db.insert('endorsements', {
                      'typeTitle': selectedType,
                      'fullText': 'SCANNED PAPER RECORD',
                      'date': DateFormat('yyyy-MM-dd').format(sigDate),
                      'scanImagePath': imagePath,
                      'studentName': '',
                      'instructorName': '',
                      'cfiNumber': '',
                      'cfiReEndDate': '',
                      'studentCert': '',
                      'aircraft': '',
                      'signaturePath': null,
                    });
                    if (context.mounted) {
                      Navigator.pop(context);
                      _loadEndorsements();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Scan saved to Wallet!'),
                          backgroundColor: Colors.green,
                        ),
                      );
                    }
                  },
                  child: const Text('Save to Wallet'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // --- SMART AUTO-GENERATING ADD DIALOG (WITH 89 FR 80020 REED & DIGITAL SEAL) ---
  void _showAddDialog() {
    String selectedCategory = _endorsementCategories.keys.first;
    String selectedType = _endorsementCategories[selectedCategory]!.keys.first;
    final signatureDate = DateTime.now();

    final studentNameCtrl = TextEditingController();
    final cfiNameCtrl = TextEditingController();
    final cfiCertCtrl = TextEditingController();
    final cfiReEndCtrl = TextEditingController();

    ControllerLookup dynamicCtrls = {};

    void parsePlaceholders(String text) {
      final exp = RegExp(r'\[(.*?)\]');
      final matches = exp.allMatches(text);
      final found = matches.map((m) => m.group(0)!).toSet();

      found.removeWhere(
        (p) =>
            p.toLowerCase().contains('first name') ||
            p.toLowerCase().contains('student name') ||
            p.toLowerCase() == '[date]',
      );

      final ControllerLookup updated = {};
      for (final p in found) {
        updated[p] = dynamicCtrls[p] ?? TextEditingController();
      }
      for (final entry in dynamicCtrls.entries) {
        if (!updated.containsKey(entry.key)) {
          entry.value.dispose();
        }
      }
      dynamicCtrls = updated;
    }

    parsePlaceholders(_endorsementCategories[selectedCategory]![selectedType]!);

    final sigController = SignatureController(
      penStrokeWidth: 3,
      penColor: Colors.black,
      exportBackgroundColor: Colors.transparent,
    );

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            String getPreviewText() {
              String txt =
                  _endorsementCategories[selectedCategory]![selectedType]!;
              txt = txt.replaceAll(
                RegExp(r'\[First name, MI, Last name\]', caseSensitive: false),
                studentNameCtrl.text.isEmpty
                    ? '[First name, MI, Last name]'
                    : studentNameCtrl.text,
              );
              txt = txt.replaceAll(
                RegExp(r'\[date\]', caseSensitive: false),
                DateFormat('MM/dd/yyyy').format(signatureDate),
              );
              dynamicCtrls.forEach((key, ctrl) {
                txt = txt.replaceAll(key, ctrl.text.isEmpty ? key : ctrl.text);
              });
              return txt;
            }

            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
                left: 20,
                right: 20,
                top: 20,
              ),
              child: SizedBox(
                height: MediaQuery.of(context).size.height * 0.90,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'New Endorsement',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: Colors.blueAccent,
                      ),
                    ),
                    const Divider(),
                    Expanded(
                      child: ListView(
                        children: [
                          DropdownButtonFormField<String>(
                            decoration: const InputDecoration(
                              labelText: 'Certificate / Category',
                              border: OutlineInputBorder(),
                            ),
                            initialValue: selectedCategory,
                            isExpanded: true,
                            items: _endorsementCategories.keys
                                .map(
                                  (k) => DropdownMenuItem(
                                    value: k,
                                    child: Text(
                                      k,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setModalState(() {
                                  selectedCategory = val;
                                  selectedType =
                                      _endorsementCategories[selectedCategory]!
                                          .keys
                                          .first;
                                  parsePlaceholders(
                                    _endorsementCategories[selectedCategory]![
                                        selectedType]!,
                                  );
                                });
                              }
                            },
                          ),
                          const SizedBox(height: 16),
                          DropdownButtonFormField<String>(
                            decoration: const InputDecoration(
                              labelText: 'Specific Endorsement',
                              border: OutlineInputBorder(),
                            ),
                            initialValue: selectedType,
                            isExpanded: true,
                            items: _endorsementCategories[selectedCategory]!
                                .keys
                                .map(
                                  (k) => DropdownMenuItem(
                                    value: k,
                                    child: Text(
                                      k,
                                      style: const TextStyle(fontSize: 13),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setModalState(() {
                                  selectedType = val;
                                  parsePlaceholders(
                                    _endorsementCategories[selectedCategory]![
                                        selectedType]!,
                                  );
                                });
                              }
                            },
                          ),
                          const Padding(
                            padding: EdgeInsets.only(top: 16, bottom: 8),
                            child: Text(
                              'Student Information',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Colors.blueAccent,
                              ),
                            ),
                          ),
                          TextField(
                            controller: studentNameCtrl,
                            decoration: const InputDecoration(
                              labelText:
                                  'Student Name (First name, MI, Last name)',
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (_) => setModalState(() {}),
                          ),
                          const SizedBox(height: 12),
                          ...dynamicCtrls.keys.map((key) {
                            String label =
                                key.replaceAll('[', '').replaceAll(']', '');
                            label = label[0].toUpperCase() + label.substring(1);

                            final isConditionsField =
                                label.toLowerCase().contains('condition') ||
                                    label.toLowerCase().contains('limitation');

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: TextField(
                                controller: dynamicCtrls[key],
                                maxLines: isConditionsField ? 3 : 1,
                                keyboardType: isConditionsField
                                    ? TextInputType.multiline
                                    : TextInputType.text,
                                decoration: InputDecoration(
                                  labelText: isConditionsField
                                      ? 'Conditions & Limitations'
                                      : label,
                                  alignLabelWithHint: isConditionsField,
                                  border: const OutlineInputBorder(),
                                ),
                                onChanged: (_) => setModalState(() {}),
                              ),
                            );
                          }),
                          const Padding(
                            padding: EdgeInsets.only(top: 8, bottom: 8),
                            child: Text(
                              'Certifying Instructor (FAA 89 FR 80020)',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Colors.blueAccent,
                              ),
                            ),
                          ),
                          TextField(
                            controller: cfiNameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Instructor Name',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: cfiCertCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'CFI Cert Number',
                                    hintText: '1234567CFI',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: cfiReEndCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'REED (MM/YYYY)',
                                    hintText: '12/2027',
                                    helperText: 'Recent Exp. End Date',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: Colors.blueAccent.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color:
                                      Colors.blueAccent.withValues(alpha: 0.5),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Regulatory Text Preview (AC 61-65K):',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.blueAccent,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    getPreviewText(),
                                    style: const TextStyle(
                                      fontStyle: FontStyle.italic,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const Text(
                            'Instructor Signature:',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              color: Colors.white,
                              child: Signature(
                                controller: sigController,
                                height: 120,
                                backgroundColor: Colors.white,
                              ),
                            ),
                          ),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: () => sigController.clear(),
                              icon: const Icon(Icons.clear),
                              label: const Text('Clear Canvas'),
                            ),
                          ),
                        ],
                      ),
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        backgroundColor: Colors.blueAccent,
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.verified),
                      label: const Text(
                        'Sign, Seal & Add to Wallet',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      onPressed: () async {
                        if (studentNameCtrl.text.trim().isEmpty ||
                            cfiNameCtrl.text.trim().isEmpty ||
                            cfiCertCtrl.text.trim().isEmpty ||
                            sigController.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Student name, CFI name, CFI number, and signature are required.',
                              ),
                              backgroundColor: Colors.orange,
                            ),
                          );
                          return;
                        }

                        final reedText = cfiReEndCtrl.text.trim();
                        if (reedText.isNotEmpty &&
                            !Ed25519Signer.isValidReEndDate(reedText)) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Enter CFI Recent Experience End Date as MM/YYYY (e.g., 12/2027).',
                              ),
                              backgroundColor: Colors.orange,
                            ),
                          );
                          return;
                        }

                        String? sigPath;
                        final sigBytes = await sigController.toPngBytes();
                        if (sigBytes != null) {
                          final dir = await getApplicationDocumentsDirectory();
                          final file = File(
                            '${dir.path}/end_sig_${DateTime.now().millisecondsSinceEpoch}.png',
                          );
                          await file.writeAsBytes(sigBytes);
                          sigPath = file.path;
                        }

                        final dbCert =
                            dynamicCtrls['[certificate number]']?.text ?? '';
                        final dbAircraft = dynamicCtrls['[M/M]']?.text ??
                            dynamicCtrls['[aircraft category and class]']
                                ?.text ??
                            '';
                        final formattedDate =
                            DateFormat('yyyy-MM-dd').format(signatureDate);

                        final record = <String, dynamic>{
                          'typeTitle': selectedType,
                          'fullText': getPreviewText(),
                          'studentName': studentNameCtrl.text.trim(),
                          'studentCert': dbCert.trim(),
                          'aircraft': dbAircraft.trim(),
                          'instructorName': cfiNameCtrl.text.trim(),
                          'cfiNumber': cfiCertCtrl.text.trim(),
                          'cfiReEndDate': reedText,
                          'date': formattedDate,
                          'signaturePath': sigPath,
                          'scanImagePath': null,
                        };

                        // Cryptographically seal the endorsement record (AC 120-78B)
                        final proof = await Ed25519Signer.signPayload(record);
                        record['signerPublicKeyHex'] = proof.publicKeyHex;
                        record['payloadSha256'] = proof.payloadSha256;
                        record['ed25519SignatureB64'] = proof.signatureB64;
                        record['signedAtUtc'] = proof.signedAtUtc;

                        final db = await DatabaseHelper.instance.database;
                        await db.insert('endorsements', record);

                        if (context.mounted) {
                          Navigator.pop(context);
                          _loadEndorsements();
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Endorsement sealed (${proof.shortSealId}) & saved!',
                              ),
                              backgroundColor: Colors.green,
                            ),
                          );
                        }
                      },
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      studentNameCtrl.dispose();
      cfiNameCtrl.dispose();
      cfiCertCtrl.dispose();
      cfiReEndCtrl.dispose();
      for (final ctrl in dynamicCtrls.values) {
        ctrl.dispose();
      }
      sigController.dispose();
    });
  }

  // --- PDF EXPORT LOGIC (WITH EMBEDDED QR VERIFICATION SEAL) ---
  Future<void> _exportToPdf(EndorsementRow endorsement) async {
    final pdf = pw.Document();

    pw.MemoryImage? scanImage;
    if (endorsement.containsKey('scanImagePath') &&
        endorsement['scanImagePath'] != null) {
      final file = File(endorsement['scanImagePath']);
      if (file.existsSync()) scanImage = pw.MemoryImage(file.readAsBytesSync());
    }

    pw.MemoryImage? sigImage;
    if (endorsement['signaturePath'] != null) {
      final file = File(endorsement['signaturePath']);
      if (file.existsSync()) sigImage = pw.MemoryImage(file.readAsBytesSync());
    }

    final hasSeal = _hasDigitalSeal(endorsement);
    final hash = endorsement['payloadSha256']?.toString() ?? '';
    final sealId =
        hash.length >= 12 ? 'PD-${hash.substring(0, 12).toUpperCase()}' : '';
    final reed = endorsement['cfiReEndDate']?.toString() ?? '';
    final qrData =
        hasSeal ? Ed25519Signer.buildQrVerificationPayload(endorsement) : '';

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(40),
        build: (pw.Context context) {
          return pw.Container(
            padding: const pw.EdgeInsets.all(30),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.blue900, width: 4),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Center(
                  child: pw.Text(
                    'OFFICIAL ENDORSEMENT',
                    style: pw.TextStyle(
                      fontSize: 24,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.blue900,
                    ),
                  ),
                ),
                pw.SizedBox(height: 10),
                pw.Center(
                  child: pw.Text(
                    endorsement['typeTitle'],
                    style: pw.TextStyle(
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
                pw.SizedBox(height: 36),
                if (scanImage != null)
                  pw.Expanded(
                    child: pw.Center(
                      child: pw.Image(scanImage, fit: pw.BoxFit.contain),
                    ),
                  )
                else ...[
                  pw.Text(
                    endorsement['fullText'],
                    style: const pw.TextStyle(fontSize: 14, lineSpacing: 5),
                  ),
                  pw.SizedBox(height: 50),
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            "Date: ${endorsement['date']}",
                            style: const pw.TextStyle(fontSize: 12),
                          ),
                          pw.SizedBox(height: 8),
                          pw.Text(
                            "Instructor: ${endorsement['instructorName']}",
                            style: const pw.TextStyle(fontSize: 12),
                          ),
                          pw.Text(
                            "CFI Cert: ${endorsement['cfiNumber']}",
                            style: const pw.TextStyle(fontSize: 12),
                          ),
                          if (reed.isNotEmpty)
                            pw.Text(
                              'Recency End (REED): $reed',
                              style: const pw.TextStyle(fontSize: 12),
                            ),
                        ],
                      ),
                      pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.center,
                        children: [
                          if (sigImage != null)
                            pw.Container(
                              height: 60,
                              width: 150,
                              child: pw.Image(sigImage, fit: pw.BoxFit.contain),
                            )
                          else
                            pw.SizedBox(height: 60, width: 150),
                          pw.Container(
                            height: 1,
                            width: 150,
                            color: PdfColors.black,
                          ),
                          pw.SizedBox(height: 4),
                          pw.Text(
                            'Certifying Instructor Signature',
                            style: const pw.TextStyle(fontSize: 10),
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (hasSeal) ...[
                    pw.Spacer(),
                    pw.Divider(color: PdfColors.grey400),
                    pw.SizedBox(height: 8),
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: pw.CrossAxisAlignment.center,
                      children: [
                        pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              'DIGITAL RECORD SEAL (FAA AC 120-78B)',
                              style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.bold,
                                color: PdfColors.blue900,
                              ),
                            ),
                            pw.SizedBox(height: 3),
                            pw.Text(
                              'Seal ID: $sealId',
                              style: const pw.TextStyle(fontSize: 9),
                            ),
                            pw.Text(
                              'Sealed UTC: ${(endorsement['signedAtUtc'] ?? '').toString().split('.').first}Z',
                              style: const pw.TextStyle(
                                fontSize: 8,
                                color: PdfColors.grey700,
                              ),
                            ),
                          ],
                        ),
                        pw.BarcodeWidget(
                          barcode: pw.Barcode.qrCode(),
                          data: qrData,
                          width: 60,
                          height: 60,
                        ),
                      ],
                    ),
                  ],
                ],
              ],
            ),
          );
        },
      ),
    );

    final safeTitle = endorsement['typeTitle']
        .toString()
        .replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_');
    await Printing.sharePdf(
      bytes: await pdf.save(),
      filename: 'Endorsement_$safeTitle.pdf',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Digital Endorsements Wallet')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          showModalBottomSheet(
            context: context,
            builder: (context) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                  padding: EdgeInsets.all(16.0),
                  child: Text(
                    'Add Endorsement',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.draw, color: Colors.blueAccent),
                  title: const Text('Create Digital Endorsement'),
                  subtitle: const Text('Hand your phone to a CFI to sign'),
                  onTap: () {
                    Navigator.pop(context);
                    _showAddDialog();
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.document_scanner,
                    color: Colors.orangeAccent,
                  ),
                  title: const Text('Scan Paper Endorsement'),
                  subtitle: const Text('Take a photo of your paper logbook'),
                  onTap: () {
                    Navigator.pop(context);
                    _scanPaperEndorsement();
                  },
                ),
                const SizedBox(height: 20),
              ],
            ),
          );
        },
        icon: const Icon(Icons.add_task),
        label: const Text('New Endorsement'),
        backgroundColor: Colors.blueAccent,
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _endorsements.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.account_balance_wallet_outlined,
                        size: 80,
                        color: Colors.white.withValues(alpha: 0.2),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Your Wallet is Empty',
                        style: TextStyle(fontSize: 18, color: Colors.white70),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Create a digital signature or scan a paper record.',
                        style: TextStyle(color: Colors.white54),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(top: 12, bottom: 80),
                  itemCount: _endorsements.length,
                  itemBuilder: (context, index) {
                    final end = _endorsements[index];
                    final scanPath = end['scanImagePath']?.toString() ?? '';
                    final isScanned = scanPath.isNotEmpty;
                    final hasScanFile =
                        isScanned && File(scanPath).existsSync();
                    final hasSeal = _hasDigitalSeal(end);
                    final reed = end['cfiReEndDate']?.toString() ?? '';

                    final catColor = _getCategoryColor(end['typeTitle']);
                    final catIcon = _getCategoryIcon(end['typeTitle']);
                    final isExpired = _isExpired(end['typeTitle'], end['date']);

                    return Card(
                      margin: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      elevation: 4,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: isExpired
                              ? Colors.redAccent
                              : catColor.withValues(alpha: 0.5),
                          width: 1.5,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: 4.0,
                                    right: 12.0,
                                  ),
                                  child: Icon(
                                    catIcon,
                                    color:
                                        isExpired ? Colors.redAccent : catColor,
                                    size: 28,
                                  ),
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        end['typeTitle'],
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                          color: isExpired
                                              ? Colors.redAccent
                                              : catColor,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        children: [
                                          if (isExpired)
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: Colors.redAccent
                                                    .withValues(alpha: 0.2),
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                                border: Border.all(
                                                  color: Colors.redAccent,
                                                ),
                                              ),
                                              child: const Text(
                                                'EXPIRED (OVER 90 DAYS)',
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                  color: Colors.redAccent,
                                                ),
                                              ),
                                            ),
                                          if (hasSeal)
                                            InkWell(
                                              onTap: () =>
                                                  _showSealInspectionDialog(
                                                end,
                                              ),
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 6,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: Colors.green
                                                      .withValues(alpha: 0.18),
                                                  borderRadius:
                                                      BorderRadius.circular(4),
                                                  border: Border.all(
                                                    color: Colors.green,
                                                  ),
                                                ),
                                                child: const Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Icon(
                                                      Icons.verified_user,
                                                      size: 11,
                                                      color: Colors.green,
                                                    ),
                                                    SizedBox(width: 4),
                                                    Text(
                                                      'VERIFIED SEAL',
                                                      style: TextStyle(
                                                        fontSize: 10,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        color: Colors.green,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(
                                        Icons.picture_as_pdf,
                                        color: Colors.orangeAccent,
                                      ),
                                      tooltip: 'Export to PDF',
                                      onPressed: () => _exportToPdf(end),
                                    ),
                                    IconButton(
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        color: Colors.redAccent,
                                      ),
                                      onPressed: () {
                                        showDialog(
                                          context: context,
                                          builder: (c) => AlertDialog(
                                            title: const Text(
                                              'Delete Endorsement?',
                                            ),
                                            content: const Text(
                                              'This cannot be undone.',
                                            ),
                                            actions: [
                                              TextButton(
                                                onPressed: () =>
                                                    Navigator.pop(c),
                                                child: const Text('Cancel'),
                                              ),
                                              ElevatedButton(
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor:
                                                      Colors.redAccent,
                                                  foregroundColor: Colors.white,
                                                ),
                                                onPressed: () {
                                                  _deleteEndorsement(end['id']);
                                                  Navigator.pop(c);
                                                },
                                                child: const Text('Delete'),
                                              ),
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const Divider(),
                            if (isScanned) ...[
                              const Row(
                                children: [
                                  Icon(
                                    Icons.document_scanner,
                                    size: 16,
                                    color: Colors.orangeAccent,
                                  ),
                                  SizedBox(width: 8),
                                  Text(
                                    'SCANNED PAPER RECORD',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.orangeAccent,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              if (hasScanFile)
                                GestureDetector(
                                  onTap: () {
                                    showDialog(
                                      context: context,
                                      builder: (_) => Dialog(
                                        backgroundColor: Colors.transparent,
                                        child: InteractiveViewer(
                                          panEnabled: true,
                                          minScale: 1.0,
                                          maxScale: 4.0,
                                          child: Image.file(File(scanPath)),
                                        ),
                                      ),
                                    );
                                  },
                                  child: Container(
                                    height: 120,
                                    width: double.infinity,
                                    decoration: BoxDecoration(
                                      border: Border.all(color: Colors.white24),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          child: Image.file(
                                            File(scanPath),
                                            fit: BoxFit.cover,
                                          ),
                                        ),
                                        const Center(
                                          child: Icon(
                                            Icons.zoom_in,
                                            color: Colors.white,
                                            size: 40,
                                            shadows: [
                                              Shadow(
                                                color: Colors.black,
                                                blurRadius: 10,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              else
                                const Text(
                                  'Scanned image file not found on this device.',
                                  style: TextStyle(
                                    color: Colors.grey,
                                    fontStyle: FontStyle.italic,
                                    fontSize: 12,
                                  ),
                                ),
                            ] else ...[
                              Text(
                                end['fullText'],
                                style: const TextStyle(
                                  height: 1.4,
                                  fontSize: 13,
                                  color: Colors.white70,
                                ),
                              ),
                              const SizedBox(height: 16),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        "Date: ${end['date']}",
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        "CFI: ${end['instructorName']}",
                                        style: const TextStyle(
                                          color: Colors.grey,
                                          fontSize: 12,
                                        ),
                                      ),
                                      Text(
                                        "Cert: ${end['cfiNumber']}${reed.isNotEmpty ? ' • REED: $reed' : ''}",
                                        style: const TextStyle(
                                          color: Colors.grey,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (end['signaturePath'] != null &&
                                      File(end['signaturePath']).existsSync())
                                    Container(
                                      height: 40,
                                      width: 100,
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Image.file(
                                        File(end['signaturePath']),
                                        fit: BoxFit.contain,
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
