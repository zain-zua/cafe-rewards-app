/// A user's role — determines which shell/routes they land on. Backed by
/// the `role` field on their `users/{uid}` Firestore doc.
///
/// The security rules read this same field to decide what each account may
/// do. That's safe because the rules never let the app change `role`: it
/// can only be set by hand in the Firebase console.
enum UserRole {
  customer,
  owner,

  /// The one shared account the till tablet signs in with — not a
  /// person. Opens straight to the scanner.
  staff;

  /// Unknown or missing values fall back to [customer], the role with
  /// the least access.
  static UserRole fromString(String? value) => switch (value) {
    'owner' => UserRole.owner,
    'staff' => UserRole.staff,
    _ => UserRole.customer,
  };
}

/// A signed-in app user: a customer, the owner, or the shared staff
/// account used by the till tablet.
///
/// Pure data, no Firebase imports: `AuthRepository` maps a Firestore doc
/// snapshot to/from this type, so nothing else needs to know Firestore
/// exists.
class AppUser {
  const AppUser({
    required this.uid,
    required this.email,
    required this.role,
    required this.stampCount,
    required this.marketingOptIn,
    this.name = '',
    this.emailVerified = false,
    this.customerCode,
  });

  /// The permanent code in the customer's QR (see `CustomerCode`). Null
  /// only for profiles made before codes existed, until one is added.
  final String? customerCode;

  /// Whether the email link has been clicked. Comes from Firebase Auth,
  /// not the Firestore profile, so it's not in [toMap]. Google/Apple
  /// accounts are verified automatically.
  final bool emailVerified;

  final String uid;
  final String email;
  final UserRole role;

  /// Display name from sign-up. Empty for accounts set up by hand
  /// (owner, staff) unless added in the console.
  final String name;

  /// Denormalized onto the user doc for cheap display — see "Reads over
  /// writes" in architecture_conventions.md. Never recomputed from
  /// `stampLedger` client-side.
  final int stampCount;

  final bool marketingOptIn;

  factory AppUser.fromMap(
    String uid,
    Map<String, dynamic> map, {
    bool emailVerified = false,
  }) => AppUser(
    uid: uid,
    emailVerified: emailVerified,
    email: map['email'] as String? ?? '',
    role: UserRole.fromString(map['role'] as String?),
    stampCount: map['stampCount'] as int? ?? 0,
    marketingOptIn: map['marketingOptIn'] as bool? ?? false,
    name: map['name'] as String? ?? '',
    customerCode: map['customerCode'] as String?,
  );

  /// This user with [code] as their customer code.
  AppUser withCustomerCode(String code) => AppUser(
    uid: uid,
    email: email,
    role: role,
    stampCount: stampCount,
    marketingOptIn: marketingOptIn,
    name: name,
    emailVerified: emailVerified,
    customerCode: code,
  );

  /// The fields the app writes. `createdAt` is added by the repository,
  /// since it's a server timestamp (a Firestore type, kept out of here).
  Map<String, dynamic> toMap() => {
    'email': email,
    'role': role.name,
    'stampCount': stampCount,
    'marketingOptIn': marketingOptIn,
    'name': name,
    'customerCode': ?customerCode,
  };
}
