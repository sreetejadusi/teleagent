import 'package:flutter_test/flutter_test.dart';
import 'package:teleagent/core/utils/csv_helper.dart';
import 'package:teleagent/core/utils/phone_normalizer.dart';

void main() {
  group('PhoneNormalizer', () {
    test('normalizes spacing, dashes, and 00 prefix', () {
      expect(PhoneNormalizer.normalize('+91 98765-43210'), '+919876543210');
      expect(PhoneNormalizer.normalize('0091 (98765) 43210'), '+919876543210');
      expect(PhoneNormalizer.normalize('98765 43210'), '9876543210');
    });

    test('produces identical dedupe keys across local and +91 variants', () {
      expect(PhoneNormalizer.dedupeKey('+91 98765 43210'), '9876543210');
      expect(PhoneNormalizer.dedupeKey('09876543210'), '9876543210');
      expect(PhoneNormalizer.dedupeKey('9876543210'), '9876543210');
    });

    test('validates realistic phone lengths', () {
      expect(PhoneNormalizer.isValid('+919876543210'), isTrue);
      expect(PhoneNormalizer.isValid('12345'), isFalse);
    });
  });

  group('CsvHelper', () {
    test('auto-detects Name, Phone, Tag, and Notes columns via regex', () {
      const csv = '''Customer Name,Mobile No,Segment,Remarks
"Ravi Kumar",+91 98765 43210,VIP;Weekend,Interested in upgrade
"Priya, S.",9876501234,Lead,"Call after 5pm"''';

      final parsed = CsvHelper.parseContactsCsv(csv);
      expect(parsed.length, 2);
      expect(parsed[0].name, 'Ravi Kumar');
      expect(parsed[0].phoneNumber, '+919876543210');
      expect(parsed[0].tags, ['VIP', 'Weekend']);
      expect(parsed[0].notes, 'Interested in upgrade');
      expect(parsed[1].name, 'Priya, S.');
      expect(parsed[1].phoneNumber, '9876501234');
      expect(parsed[1].tags, ['Lead']);
    });

    test('detects phone column heuristically when header is missing', () {
      const csv = '''Amit,+91 90000 11111
Neha,9000022222''';
      final parsed = CsvHelper.parseContactsCsv(csv);
      expect(parsed.length, 2);
      expect(parsed[0].name, 'Amit');
      expect(parsed[0].phoneNumber, '+919000011111');
      expect(parsed[1].name, 'Neha');
    });

    test('parses comma and newline bulk paste inputs', () {
      const raw = '''
+91 98765 43210, 9123456789
Karan Verma - 9988776655
Sneha, +919811122233, Repeat
''';
      final parsed = CsvHelper.parseBulkPaste(raw);
      expect(parsed.length, 4);
      expect(parsed[0].phoneNumber, '+919876543210');
      expect(parsed[1].phoneNumber, '9123456789');
      expect(parsed[2].name, 'Karan Verma');
      expect(parsed[2].phoneNumber, '9988776655');
      expect(parsed[3].name, 'Sneha');
      expect(parsed[3].tags, ['Repeat']);
    });
  });
}
