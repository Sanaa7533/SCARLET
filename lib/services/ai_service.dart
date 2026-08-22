import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AIService {
  // ── Key loaded from .env — never hardcode in source ──
  static String get _apiKey => dotenv.env['GEMINI_API_KEY'] ?? '';

  // ── Correct model string as of 2025 ──
  static GenerativeModel get _model => GenerativeModel(
        model: 'gemini-1.5-flash',
        apiKey: _apiKey,
      );

  // ── FEATURE 1: Crisis Intelligence Panel ─────────────────────────────────
  static Future<String> getCrisisIntelligence({
    required String bloodGroup,
    required String city,
    required String urgency,
    required String hospital,
  }) async {
    try {
      final donorsResult = await Supabase.instance.client
          .from('users')
          .select('id')
          .eq('blood_group', bloodGroup)
          .eq('city', city)
          .eq('role', 'donor')
          .eq('is_available', true);

      final activeDonorCount = (donorsResult as List).length;

      final prompt = '''
You are an intelligent assistant for SCARLET, an emergency blood donation system.

Real-time data:
- Blood group needed: $bloodGroup
- City: $city
- Hospital: $hospital
- Urgency: $urgency
- Active donors with matching blood group in this city RIGHT NOW: $activeDonorCount

Generate a calm, reassuring 2-3 line intelligence report for the patient who is waiting.
Include: estimated response time based on donor count, what is happening right now, and one reassuring line.
Tone: calm, professional, human. NOT robotic.
Keep it under 60 words total.
No bullet points. Just flowing sentences.
''';

      final response =
          await _model.generateContent([Content.text(prompt)]).timeout(
        const Duration(seconds: 10),
      );
      return response.text ?? _fallbackCrisis(activeDonorCount, city);
    } catch (e) {
      return 'Your request has been sent to all matching donors in $city. Help is on the way — stay calm and keep your phone nearby.';
    }
  }

  static String _fallbackCrisis(int donorCount, String city) {
    if (donorCount == 0) {
      return 'Your request is live. Donors outside your immediate area are also being notified. Please stay available on your phone.';
    } else if (donorCount <= 2) {
      return '$donorCount matching donor${donorCount == 1 ? '' : 's'} in $city has been notified. Response is expected within 15-30 minutes.';
    } else {
      return '$donorCount donors in $city have been notified. Based on current activity, you should hear back within minutes.';
    }
  }

  // ── FEATURE 2: Smart Donor Briefing ──────────────────────────────────────
  static Future<String> getDonorBriefing({
    required String bloodGroup,
    required String hospital,
    required String city,
    required String urgency,
    required String patientName,
  }) async {
    try {
      final prompt = '''
You are a briefing assistant for SCARLET blood donation app.

A donor is about to accept this request:
- Blood group: $bloodGroup
- Hospital: $hospital
- City: $city
- Urgency: $urgency
- Patient name: $patientName

Write a 2-line donor briefing that:
1. Explains the weight and importance of this specific request
2. Encourages the donor to act

Tone: serious, human, motivating. NOT dramatic or over-emotional.
Under 40 words. No bullet points.
''';

      final response =
          await _model.generateContent([Content.text(prompt)]).timeout(
        const Duration(seconds: 10),
      );
      return response.text ??
          'This patient at $hospital needs $bloodGroup blood urgently. Your decision in the next few seconds could change everything for them.';
    } catch (e) {
      return 'This patient at $hospital needs $bloodGroup blood urgently. Your response could be critical.';
    }
  }

  // ── FEATURE 3: Post-Accept Care Message ──────────────────────────────────
  static Future<String> getPostAcceptCareMessage({
    required String donorName,
    required String bloodGroup,
  }) async {
    try {
      final prompt = '''
A blood donor just donated. Give them a warm, personalized post-donation care message.

Donor name: $donorName
Blood group: $bloodGroup

Include:
- A genuine thank you (mention their name)
- One specific health tip relevant to $bloodGroup donors
- When they can donate again (whole blood = 90 days, platelets = 7 days — assume whole blood)

Tone: warm, caring, personal. Like a doctor who actually cares.
Under 50 words. No bullet points. Flowing sentences.
''';

      final response =
          await _model.generateContent([Content.text(prompt)]).timeout(
        const Duration(seconds: 10),
      );
      return response.text ??
          'Thank you $donorName. You may have just saved a life. Please rest, drink plenty of fluids, and avoid strenuous activity for 24 hours. You can donate again in 90 days.';
    } catch (e) {
      return 'Thank you $donorName. Please rest and drink plenty of fluids today. You can donate again in 90 days.';
    }
  }

  // ── FEATURE 4: Patient Emotional Support ─────────────────────────────────
  static Future<String> getPatientSupportMessage({
    required String bloodGroup,
    required String city,
    required String hospital,
  }) async {
    try {
      final pendingRequests = await Supabase.instance.client
          .from('requests')
          .select('id')
          .eq('city', city)
          .eq('status', 'pending');

      final cityActivity = (pendingRequests as List).length;

      final prompt = '''
A patient is waiting for a blood donor on an emergency app called SCARLET.

Context:
- Their blood group: $bloodGroup
- City: $city
- Hospital: $hospital
- Total active blood requests in $city right now: $cityActivity

Write a SHORT emotional support message for this patient who is scared and waiting.
Make them feel:
- Not alone
- That help is coming
- Calm and hopeful

Tone: gentle, human, warm. Like a friend who understands the fear.
Under 35 words. No medical jargon. No bullet points.
''';

      final response =
          await _model.generateContent([Content.text(prompt)]).timeout(
        const Duration(seconds: 10),
      );
      return response.text ??
          'You are not alone. Donors in $city have been notified and are seeing your request right now. Help is closer than it feels.';
    } catch (e) {
      return 'You are not alone in this. Donors nearby have been notified. Stay calm — help is on the way.';
    }
  }

  // ── FEATURE 5: Blood Availability Report ─────────────────────────────────
  static Future<String> getBloodAvailabilityReport({
    required String city,
  }) async {
    try {
      final donors = await Supabase.instance.client
          .from('users')
          .select('blood_group')
          .eq('city', city)
          .eq('role', 'donor')
          .eq('is_available', true);

      final requests = await Supabase.instance.client
          .from('requests')
          .select('blood_group, urgency')
          .eq('city', city)
          .eq('status', 'pending');

      final donorList = donors as List;
      final requestList = requests as List;

      final donorMap = donorList.fold<Map<String, int>>({}, (map, d) {
        final bg = d['blood_group'] as String? ?? 'Unknown';
        map[bg] = (map[bg] ?? 0) + 1;
        return map;
      });

      final requestMap = requestList.fold<Map<String, int>>({}, (map, r) {
        final bg = r['blood_group'] as String? ?? 'Unknown';
        map[bg] = (map[bg] ?? 0) + 1;
        return map;
      });

      final urgentCount = requestList
          .where((r) => r['urgency'] == 'high' || r['urgency'] == 'critical')
          .length;

      final localReport =
          _generateLocalReport(city, donorMap, requestMap, urgentCount);

      try {
        final donorSummary = donorMap.entries
            .map((e) => '${e.key}: ${e.value} donors')
            .join(', ');
        final requestSummary = requestMap.entries
            .map((e) => '${e.key}: ${e.value} requests')
            .join(', ');

        final prompt = '''
Blood bank bulletin for $city.
Available donors: ${donorSummary.isEmpty ? 'none registered yet' : donorSummary}
Active requests: ${requestSummary.isEmpty ? 'none currently' : requestSummary}
Urgent requests: $urgentCount

Write a 3-line professional blood availability bulletin.
Be specific about which groups are needed vs available.
End with one action recommendation for donors.
Under 70 words. No bullet points. Professional tone.
''';

        final response =
            await _model.generateContent([Content.text(prompt)]).timeout(
          const Duration(seconds: 8),
        );
        return response.text ?? localReport;
      } catch (_) {
        return localReport;
      }
    } catch (e) {
      return 'SCARLET Blood Network — $city\nSystem is active and monitoring. Register as a donor to strengthen emergency response in your area.';
    }
  }

  static String _generateLocalReport(
    String city,
    Map<String, int> donorMap,
    Map<String, int> requestMap,
    int urgentCount,
  ) {
    final totalDonors = donorMap.values.fold(0, (a, b) => a + b);
    final totalRequests = requestMap.values.fold(0, (a, b) => a + b);

    if (totalDonors == 0 && totalRequests == 0) {
      return 'SCARLET Blood Network — $city\n'
          'No active requests at this time. $city blood supply is currently stable. '
          'Stay registered and available — emergency needs can arise at any moment.';
    }

    final shortages = requestMap.entries
        .where((e) => (donorMap[e.key] ?? 0) < e.value)
        .map((e) => e.key)
        .toList();

    final adequate = donorMap.entries
        .where((e) => (requestMap[e.key] ?? 0) == 0)
        .map((e) => e.key)
        .toList();

    final buffer = StringBuffer();
    buffer.write('$city Blood Status — ');

    if (urgentCount > 0) {
      buffer.write(
          '$urgentCount URGENT request${urgentCount > 1 ? 's' : ''} active. ');
    }

    if (shortages.isNotEmpty) {
      buffer.write(
          '${shortages.join(', ')} ${shortages.length == 1 ? 'is' : 'are'} critically needed. ');
    }

    if (adequate.isNotEmpty && adequate.length <= 3) {
      buffer.write('${adequate.join(', ')} supply is adequate. ');
    }

    buffer.write('$totalDonors donor${totalDonors == 1 ? '' : 's'} available, '
        '$totalRequests active request${totalRequests == 1 ? '' : 's'}. ');

    if (shortages.isNotEmpty) {
      buffer.write(
          'Donors with ${shortages.first} blood group are urgently needed in $city.');
    } else {
      buffer.write(
          'Current supply meets demand. Stay available for future requests.');
    }

    return buffer.toString();
  }

  // ── FEATURE 6: Units Prediction ──────────────────────────────────────────
  static String predictUnitsNeeded({
    required String bloodGroup,
    required String urgency,
    required String hospital,
    required String condition,
  }) {
    final c = condition.toLowerCase();
    int units;
    String reason;
    String advice;

    if (c.contains('accident') ||
        c.contains('trauma') ||
        c.contains('injury') ||
        c.contains('crash')) {
      units = urgency == 'high' || urgency == 'critical' ? 4 : 3;
      reason =
          'Trauma cases typically require 3-4 units due to acute blood loss.';
      advice =
          'Ensure cross-matching is done immediately on arrival at $hospital.';
    } else if (c.contains('surgery') ||
        c.contains('operation') ||
        c.contains('surgical')) {
      units = 2;
      reason =
          'Elective and emergency surgeries average 2 units as standard preparation.';
      advice =
          'Coordinate with the surgical team at $hospital for exact requirements.';
    } else if (c.contains('cancer') ||
        c.contains('chemo') ||
        c.contains('leukemia')) {
      units = 3;
      reason =
          'Oncology patients often need repeated transfusions — 3 units is a safe estimate.';
      advice =
          'Regular monitoring of hemoglobin levels is recommended throughout treatment.';
    } else if (c.contains('anemia') ||
        c.contains('anaemia') ||
        c.contains('thalassemia')) {
      units = urgency == 'high' ? 3 : 2;
      reason =
          'Chronic anemia management typically requires 2-3 units depending on severity.';
      advice =
          'Follow up with a hematologist for a long-term transfusion plan.';
    } else if (c.contains('delivery') ||
        c.contains('pregnancy') ||
        c.contains('birth') ||
        c.contains('maternal')) {
      units = 2;
      reason =
          'Obstetric emergencies require 2 units on standby as standard protocol.';
      advice = 'Ensure RhD compatibility is confirmed before transfusion.';
    } else if (c.contains('dengue') ||
        c.contains('platelet') ||
        c.contains('fever')) {
      units = 2;
      reason =
          'Dengue with platelet drop typically requires 2 units of whole blood or platelets.';
      advice =
          'Monitor platelet count every 6 hours and transfuse when below 20,000.';
    } else {
      units = urgency == 'critical'
          ? 4
          : urgency == 'high'
              ? 3
              : 2;
      reason =
          'Standard estimate based on urgency level — $urgency cases average $units units.';
      advice =
          'Consult the attending physician at $hospital to confirm exact unit requirements.';
    }

    return 'UNITS: $units\nREASON: $reason\nADVICE: $advice';
  }
}
