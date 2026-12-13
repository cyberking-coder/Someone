// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'account.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_AccountSummary _$AccountSummaryFromJson(Map<String, dynamic> json) =>
    $checkedCreate(
      '_AccountSummary',
      json,
      ($checkedConvert) {
        final val = _AccountSummary(
          id: $checkedConvert('id', (v) => v as String),
          displayName: $checkedConvert('display_name', (v) => v as String),
          status: $checkedConvert(
            'status',
            (v) => $enumDecode(_$AccountStatusEnumMap, v),
          ),
          emailVerified: $checkedConvert('email_verified', (v) => v as bool),
          roles: $checkedConvert(
            'roles',
            (v) =>
                (v as List<dynamic>?)
                    ?.map((e) => $enumDecode(_$AppRoleEnumMap, e))
                    .toList() ??
                const <AppRole>[],
          ),
          mfaVerified: $checkedConvert(
            'mfa_verified',
            (v) => v as bool? ?? false,
          ),
          deletionRequested: $checkedConvert(
            'deletion_requested',
            (v) => v as bool? ?? false,
          ),
          preferredLanguage: $checkedConvert(
            'preferred_language',
            (v) => v as String? ?? 'en',
          ),
        );
        return val;
      },
      fieldKeyMap: const {
        'displayName': 'display_name',
        'emailVerified': 'email_verified',
        'mfaVerified': 'mfa_verified',
        'deletionRequested': 'deletion_requested',
        'preferredLanguage': 'preferred_language',
      },
    );

Map<String, dynamic> _$AccountSummaryToJson(_AccountSummary instance) =>
    <String, dynamic>{
      'id': instance.id,
      'display_name': instance.displayName,
      'status': _$AccountStatusEnumMap[instance.status]!,
      'email_verified': instance.emailVerified,
      'roles': instance.roles.map((e) => _$AppRoleEnumMap[e]!).toList(),
      'mfa_verified': instance.mfaVerified,
      'deletion_requested': instance.deletionRequested,
      'preferred_language': instance.preferredLanguage,
    };

const _$AccountStatusEnumMap = {
  AccountStatus.active: 'ACTIVE',
  AccountStatus.suspended: 'SUSPENDED',
  AccountStatus.deletionPending: 'DELETION_PENDING',
  AccountStatus.deleted: 'DELETED',
};

const _$AppRoleEnumMap = {
  AppRole.customer: 'CUSTOMER',
  AppRole.listener: 'LISTENER',
  AppRole.superAdmin: 'SUPER_ADMIN',
  AppRole.operations: 'OPERATIONS',
  AppRole.quality: 'QUALITY',
  AppRole.safety: 'SAFETY',
  AppRole.finance: 'FINANCE',
  AppRole.support: 'SUPPORT',
};

_PolicyRef _$PolicyRefFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_PolicyRef', json, ($checkedConvert) {
      final val = _PolicyRef(
        id: $checkedConvert('id', (v) => v as String),
        policyType: $checkedConvert('policy_type', (v) => v as String),
        version: $checkedConvert('version', (v) => v as String),
        isDraft: $checkedConvert('is_draft', (v) => v as bool? ?? true),
      );
      return val;
    }, fieldKeyMap: const {'policyType': 'policy_type', 'isDraft': 'is_draft'});

Map<String, dynamic> _$PolicyRefToJson(_PolicyRef instance) =>
    <String, dynamic>{
      'id': instance.id,
      'policy_type': instance.policyType,
      'version': instance.version,
      'is_draft': instance.isDraft,
    };

_RegistrationRequirements _$RegistrationRequirementsFromJson(
  Map<String, dynamic> json,
) => $checkedCreate(
  '_RegistrationRequirements',
  json,
  ($checkedConvert) {
    final val = _RegistrationRequirements(
      registrationOpen: $checkedConvert('registration_open', (v) => v as bool),
      minimumAge: $checkedConvert(
        'minimum_age',
        (v) => (v as num?)?.toInt() ?? 18,
      ),
      languages: $checkedConvert(
        'languages',
        (v) =>
            (v as List<dynamic>?)?.map((e) => e as String).toList() ??
            const <String>['en', 'hi', 'hinglish'],
      ),
      policies: $checkedConvert(
        'policies',
        (v) =>
            (v as List<dynamic>?)
                ?.map((e) => PolicyRef.fromJson(e as Map<String, dynamic>))
                .toList() ??
            const <PolicyRef>[],
      ),
    );
    return val;
  },
  fieldKeyMap: const {
    'registrationOpen': 'registration_open',
    'minimumAge': 'minimum_age',
  },
);

Map<String, dynamic> _$RegistrationRequirementsToJson(
  _RegistrationRequirements instance,
) => <String, dynamic>{
  'registration_open': instance.registrationOpen,
  'minimum_age': instance.minimumAge,
  'languages': instance.languages,
  'policies': instance.policies.map((e) => e.toJson()).toList(),
};

_AppInfo _$AppInfoFromJson(Map<String, dynamic> json) => $checkedCreate(
  '_AppInfo',
  json,
  ($checkedConvert) {
    final val = _AppInfo(
      appEnv: $checkedConvert('app_env', (v) => v as String),
      usesFakeProviders: $checkedConvert(
        'uses_fake_providers',
        (v) => v as bool,
      ),
      registration: $checkedConvert(
        'registration',
        (v) => RegistrationRequirements.fromJson(v as Map<String, dynamic>),
      ),
    );
    return val;
  },
  fieldKeyMap: const {
    'appEnv': 'app_env',
    'usesFakeProviders': 'uses_fake_providers',
  },
);

Map<String, dynamic> _$AppInfoToJson(_AppInfo instance) => <String, dynamic>{
  'app_env': instance.appEnv,
  'uses_fake_providers': instance.usesFakeProviders,
  'registration': instance.registration.toJson(),
};
