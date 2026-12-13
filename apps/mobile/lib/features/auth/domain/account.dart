import 'package:freezed_annotation/freezed_annotation.dart';

part 'account.freezed.dart';
part 'account.g.dart';

enum AccountStatus {
  @JsonValue('ACTIVE')
  active,
  @JsonValue('SUSPENDED')
  suspended,
  @JsonValue('DELETION_PENDING')
  deletionPending,
  @JsonValue('DELETED')
  deleted,
}

enum AppRole {
  @JsonValue('CUSTOMER')
  customer,
  @JsonValue('LISTENER')
  listener,
  @JsonValue('SUPER_ADMIN')
  superAdmin,
  @JsonValue('OPERATIONS')
  operations,
  @JsonValue('QUALITY')
  quality,
  @JsonValue('SAFETY')
  safety,
  @JsonValue('FINANCE')
  finance,
  @JsonValue('SUPPORT')
  support,
}

/// The caller's account as reported by the server (`get_my_account`). Roles are server-derived;
/// the app uses them only to choose a screen, never to authorise anything.
@freezed
abstract class AccountSummary with _$AccountSummary {
  const factory AccountSummary({
    required String id,
    required String displayName,
    required AccountStatus status,
    required bool emailVerified,
    @Default(<AppRole>[]) List<AppRole> roles,
    @Default(false) bool mfaVerified,
    @Default(false) bool deletionRequested,
    @Default('en') String preferredLanguage,
  }) = _AccountSummary;

  const AccountSummary._();

  bool get isListener => roles.contains(AppRole.listener);
  bool get isSuspended => status == AccountStatus.suspended;

  factory AccountSummary.fromJson(Map<String, dynamic> json) => _$AccountSummaryFromJson(json);
}

@freezed
abstract class PolicyRef with _$PolicyRef {
  const factory PolicyRef({
    required String id,
    required String policyType,
    required String version,
    @Default(true) bool isDraft,
  }) = _PolicyRef;

  factory PolicyRef.fromJson(Map<String, dynamic> json) => _$PolicyRefFromJson(json);
}

@freezed
abstract class RegistrationRequirements with _$RegistrationRequirements {
  const factory RegistrationRequirements({
    required bool registrationOpen,
    @Default(18) int minimumAge,
    @Default(<String>['en', 'hi', 'hinglish']) List<String> languages,
    @Default(<PolicyRef>[]) List<PolicyRef> policies,
  }) = _RegistrationRequirements;

  factory RegistrationRequirements.fromJson(Map<String, dynamic> json) => _$RegistrationRequirementsFromJson(json);
}

/// Public runtime info from the `app-config` function.
@freezed
abstract class AppInfo with _$AppInfo {
  const factory AppInfo({
    required String appEnv,
    required bool usesFakeProviders,
    required RegistrationRequirements registration,
  }) = _AppInfo;

  factory AppInfo.fromJson(Map<String, dynamic> json) => _$AppInfoFromJson(json);
}

class RegistrationInput {
  const RegistrationInput({
    required this.email,
    required this.password,
    required this.displayName,
    required this.dateOfBirth,
    required this.preferredLanguage,
    required this.acceptedPolicyIds,
  });

  final String email;
  final String password;
  final String displayName;

  /// yyyy-MM-dd
  final String dateOfBirth;
  final String preferredLanguage;
  final List<String> acceptedPolicyIds;

  Map<String, dynamic> toJson() => {
    'email': email.trim(),
    'password': password,
    'display_name': displayName.trim(),
    'date_of_birth': dateOfBirth,
    'preferred_language': preferredLanguage,
    'accepted_policy_version_ids': acceptedPolicyIds,
  };
}
