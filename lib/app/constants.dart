class AppConstants {
  static const supabaseUrl = 'https://xtczyaniimiuqbeecfqx.supabase.co';
  static const supabaseAnonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Inh0Y3p5YW5paW1pdXFiZWVjZnF4Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzY0NDQ4NTYsImV4cCI6MjA5MjAyMDg1Nn0.GCoJwbvXVtQs0Y9vMM-xxDZkEZ4ELxQdNqUJaYl9zX0';

  // Pagination
  static const int pageSize = 20;

  // Blood groups
  static const List<String> bloodGroups = [
    'A+',
    'A-',
    'B+',
    'B-',
    'AB+',
    'AB-',
    'O+',
    'O-'
  ];

  // Urgency levels
  static const List<String> urgencyLevels = [
    'low',
    'medium',
    'high',
    'critical'
  ];
}
