// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'account.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$AccountSummary {

 String get id; String get displayName; AccountStatus get status; bool get emailVerified; List<AppRole> get roles; bool get mfaVerified; bool get deletionRequested; String get preferredLanguage;
/// Create a copy of AccountSummary
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AccountSummaryCopyWith<AccountSummary> get copyWith => _$AccountSummaryCopyWithImpl<AccountSummary>(this as AccountSummary, _$identity);

  /// Serializes this AccountSummary to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as AccountSummary;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AccountSummary&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.displayName, _this.displayName) || other.displayName == _this.displayName)&&(identical(other.status, _this.status) || other.status == _this.status)&&(identical(other.emailVerified, _this.emailVerified) || other.emailVerified == _this.emailVerified)&&const DeepCollectionEquality().equals(other.roles, _this.roles)&&(identical(other.mfaVerified, _this.mfaVerified) || other.mfaVerified == _this.mfaVerified)&&(identical(other.deletionRequested, _this.deletionRequested) || other.deletionRequested == _this.deletionRequested)&&(identical(other.preferredLanguage, _this.preferredLanguage) || other.preferredLanguage == _this.preferredLanguage));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as AccountSummary;
  return Object.hash(runtimeType,_this.id,_this.displayName,_this.status,_this.emailVerified,const DeepCollectionEquality().hash(_this.roles),_this.mfaVerified,_this.deletionRequested,_this.preferredLanguage);
}

@override
String toString() {
  final _this = this as AccountSummary;
  return 'AccountSummary(id: ${_this.id}, displayName: ${_this.displayName}, status: ${_this.status}, emailVerified: ${_this.emailVerified}, roles: ${_this.roles}, mfaVerified: ${_this.mfaVerified}, deletionRequested: ${_this.deletionRequested}, preferredLanguage: ${_this.preferredLanguage})';
}


}

/// @nodoc
abstract mixin class $AccountSummaryCopyWith<$Res>  {
  factory $AccountSummaryCopyWith(AccountSummary value, $Res Function(AccountSummary) _then) = _$AccountSummaryCopyWithImpl;
@useResult
$Res call({
 String id, String displayName, AccountStatus status, bool emailVerified, List<AppRole> roles, bool mfaVerified, bool deletionRequested, String preferredLanguage
});




}
/// @nodoc
class _$AccountSummaryCopyWithImpl<$Res>
    implements $AccountSummaryCopyWith<$Res> {
  _$AccountSummaryCopyWithImpl(this._self, this._then);

  final AccountSummary _self;
  final $Res Function(AccountSummary) _then;

/// Create a copy of AccountSummary
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? displayName = null,Object? status = null,Object? emailVerified = null,Object? roles = null,Object? mfaVerified = null,Object? deletionRequested = null,Object? preferredLanguage = null,}) {
  return _then(AccountSummary(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,displayName: null == displayName ? _self.displayName : displayName // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as AccountStatus,emailVerified: null == emailVerified ? _self.emailVerified : emailVerified // ignore: cast_nullable_to_non_nullable
as bool,roles: null == roles ? _self.roles : roles // ignore: cast_nullable_to_non_nullable
as List<AppRole>,mfaVerified: null == mfaVerified ? _self.mfaVerified : mfaVerified // ignore: cast_nullable_to_non_nullable
as bool,deletionRequested: null == deletionRequested ? _self.deletionRequested : deletionRequested // ignore: cast_nullable_to_non_nullable
as bool,preferredLanguage: null == preferredLanguage ? _self.preferredLanguage : preferredLanguage // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [AccountSummary].
extension AccountSummaryPatterns on AccountSummary {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _AccountSummary value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _AccountSummary() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _AccountSummary value)  $default,){
final _that = this;
switch (_that) {
case _AccountSummary():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _AccountSummary value)?  $default,){
final _that = this;
switch (_that) {
case _AccountSummary() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String displayName,  AccountStatus status,  bool emailVerified,  List<AppRole> roles,  bool mfaVerified,  bool deletionRequested,  String preferredLanguage)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _AccountSummary() when $default != null:
return $default(_that.id,_that.displayName,_that.status,_that.emailVerified,_that.roles,_that.mfaVerified,_that.deletionRequested,_that.preferredLanguage);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String displayName,  AccountStatus status,  bool emailVerified,  List<AppRole> roles,  bool mfaVerified,  bool deletionRequested,  String preferredLanguage)  $default,) {final _that = this;
switch (_that) {
case _AccountSummary():
return $default(_that.id,_that.displayName,_that.status,_that.emailVerified,_that.roles,_that.mfaVerified,_that.deletionRequested,_that.preferredLanguage);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String displayName,  AccountStatus status,  bool emailVerified,  List<AppRole> roles,  bool mfaVerified,  bool deletionRequested,  String preferredLanguage)?  $default,) {final _that = this;
switch (_that) {
case _AccountSummary() when $default != null:
return $default(_that.id,_that.displayName,_that.status,_that.emailVerified,_that.roles,_that.mfaVerified,_that.deletionRequested,_that.preferredLanguage);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _AccountSummary extends AccountSummary {
  const _AccountSummary({required this.id, required this.displayName, required this.status, required this.emailVerified,  List<AppRole> roles = const <AppRole>[], this.mfaVerified = false, this.deletionRequested = false, this.preferredLanguage = 'en'}): _roles = roles,super._();
  factory _AccountSummary.fromJson(Map<String, dynamic> json) => _$AccountSummaryFromJson(json);

@override final  String id;
@override final  String displayName;
@override final  AccountStatus status;
@override final  bool emailVerified;
 final  List<AppRole> _roles;
@override@JsonKey() List<AppRole> get roles {
  if (_roles is EqualUnmodifiableListView) return _roles;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_roles);
}

@override@JsonKey() final  bool mfaVerified;
@override@JsonKey() final  bool deletionRequested;
@override@JsonKey() final  String preferredLanguage;

/// Create a copy of AccountSummary
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$AccountSummaryCopyWith<_AccountSummary> get copyWith => __$AccountSummaryCopyWithImpl<_AccountSummary>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$AccountSummaryToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _AccountSummary&&(identical(other.id, id) || other.id == id)&&(identical(other.displayName, displayName) || other.displayName == displayName)&&(identical(other.status, status) || other.status == status)&&(identical(other.emailVerified, emailVerified) || other.emailVerified == emailVerified)&&const DeepCollectionEquality().equals(other.roles, _roles)&&(identical(other.mfaVerified, mfaVerified) || other.mfaVerified == mfaVerified)&&(identical(other.deletionRequested, deletionRequested) || other.deletionRequested == deletionRequested)&&(identical(other.preferredLanguage, preferredLanguage) || other.preferredLanguage == preferredLanguage));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,displayName,status,emailVerified,const DeepCollectionEquality().hash(_roles),mfaVerified,deletionRequested,preferredLanguage);
}

@override
String toString() {
    return 'AccountSummary(id: $id, displayName: $displayName, status: $status, emailVerified: $emailVerified, roles: $roles, mfaVerified: $mfaVerified, deletionRequested: $deletionRequested, preferredLanguage: $preferredLanguage)';
}


}

/// @nodoc
abstract mixin class _$AccountSummaryCopyWith<$Res> implements $AccountSummaryCopyWith<$Res> {
  factory _$AccountSummaryCopyWith(_AccountSummary value, $Res Function(_AccountSummary) _then) = __$AccountSummaryCopyWithImpl;
@override @useResult
$Res call({
 String id, String displayName, AccountStatus status, bool emailVerified, List<AppRole> roles, bool mfaVerified, bool deletionRequested, String preferredLanguage
});




}
/// @nodoc
class __$AccountSummaryCopyWithImpl<$Res>
    implements _$AccountSummaryCopyWith<$Res> {
  __$AccountSummaryCopyWithImpl(this._self, this._then);

  final _AccountSummary _self;
  final $Res Function(_AccountSummary) _then;

/// Create a copy of AccountSummary
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? displayName = null,Object? status = null,Object? emailVerified = null,Object? roles = null,Object? mfaVerified = null,Object? deletionRequested = null,Object? preferredLanguage = null,}) {
  return _then(_AccountSummary(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,displayName: null == displayName ? _self.displayName : displayName // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as AccountStatus,emailVerified: null == emailVerified ? _self.emailVerified : emailVerified // ignore: cast_nullable_to_non_nullable
as bool,roles: null == roles ? _self._roles : roles // ignore: cast_nullable_to_non_nullable
as List<AppRole>,mfaVerified: null == mfaVerified ? _self.mfaVerified : mfaVerified // ignore: cast_nullable_to_non_nullable
as bool,deletionRequested: null == deletionRequested ? _self.deletionRequested : deletionRequested // ignore: cast_nullable_to_non_nullable
as bool,preferredLanguage: null == preferredLanguage ? _self.preferredLanguage : preferredLanguage // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$PolicyRef {

 String get id; String get policyType; String get version; bool get isDraft;
/// Create a copy of PolicyRef
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PolicyRefCopyWith<PolicyRef> get copyWith => _$PolicyRefCopyWithImpl<PolicyRef>(this as PolicyRef, _$identity);

  /// Serializes this PolicyRef to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as PolicyRef;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is PolicyRef&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.policyType, _this.policyType) || other.policyType == _this.policyType)&&(identical(other.version, _this.version) || other.version == _this.version)&&(identical(other.isDraft, _this.isDraft) || other.isDraft == _this.isDraft));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as PolicyRef;
  return Object.hash(runtimeType,_this.id,_this.policyType,_this.version,_this.isDraft);
}

@override
String toString() {
  final _this = this as PolicyRef;
  return 'PolicyRef(id: ${_this.id}, policyType: ${_this.policyType}, version: ${_this.version}, isDraft: ${_this.isDraft})';
}


}

/// @nodoc
abstract mixin class $PolicyRefCopyWith<$Res>  {
  factory $PolicyRefCopyWith(PolicyRef value, $Res Function(PolicyRef) _then) = _$PolicyRefCopyWithImpl;
@useResult
$Res call({
 String id, String policyType, String version, bool isDraft
});




}
/// @nodoc
class _$PolicyRefCopyWithImpl<$Res>
    implements $PolicyRefCopyWith<$Res> {
  _$PolicyRefCopyWithImpl(this._self, this._then);

  final PolicyRef _self;
  final $Res Function(PolicyRef) _then;

/// Create a copy of PolicyRef
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? policyType = null,Object? version = null,Object? isDraft = null,}) {
  return _then(PolicyRef(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,policyType: null == policyType ? _self.policyType : policyType // ignore: cast_nullable_to_non_nullable
as String,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as String,isDraft: null == isDraft ? _self.isDraft : isDraft // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [PolicyRef].
extension PolicyRefPatterns on PolicyRef {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _PolicyRef value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _PolicyRef() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _PolicyRef value)  $default,){
final _that = this;
switch (_that) {
case _PolicyRef():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _PolicyRef value)?  $default,){
final _that = this;
switch (_that) {
case _PolicyRef() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String policyType,  String version,  bool isDraft)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _PolicyRef() when $default != null:
return $default(_that.id,_that.policyType,_that.version,_that.isDraft);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String policyType,  String version,  bool isDraft)  $default,) {final _that = this;
switch (_that) {
case _PolicyRef():
return $default(_that.id,_that.policyType,_that.version,_that.isDraft);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String policyType,  String version,  bool isDraft)?  $default,) {final _that = this;
switch (_that) {
case _PolicyRef() when $default != null:
return $default(_that.id,_that.policyType,_that.version,_that.isDraft);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _PolicyRef implements PolicyRef {
  const _PolicyRef({required this.id, required this.policyType, required this.version, this.isDraft = true});
  factory _PolicyRef.fromJson(Map<String, dynamic> json) => _$PolicyRefFromJson(json);

@override final  String id;
@override final  String policyType;
@override final  String version;
@override@JsonKey() final  bool isDraft;

/// Create a copy of PolicyRef
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PolicyRefCopyWith<_PolicyRef> get copyWith => __$PolicyRefCopyWithImpl<_PolicyRef>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PolicyRefToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _PolicyRef&&(identical(other.id, id) || other.id == id)&&(identical(other.policyType, policyType) || other.policyType == policyType)&&(identical(other.version, version) || other.version == version)&&(identical(other.isDraft, isDraft) || other.isDraft == isDraft));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,policyType,version,isDraft);
}

@override
String toString() {
    return 'PolicyRef(id: $id, policyType: $policyType, version: $version, isDraft: $isDraft)';
}


}

/// @nodoc
abstract mixin class _$PolicyRefCopyWith<$Res> implements $PolicyRefCopyWith<$Res> {
  factory _$PolicyRefCopyWith(_PolicyRef value, $Res Function(_PolicyRef) _then) = __$PolicyRefCopyWithImpl;
@override @useResult
$Res call({
 String id, String policyType, String version, bool isDraft
});




}
/// @nodoc
class __$PolicyRefCopyWithImpl<$Res>
    implements _$PolicyRefCopyWith<$Res> {
  __$PolicyRefCopyWithImpl(this._self, this._then);

  final _PolicyRef _self;
  final $Res Function(_PolicyRef) _then;

/// Create a copy of PolicyRef
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? policyType = null,Object? version = null,Object? isDraft = null,}) {
  return _then(_PolicyRef(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,policyType: null == policyType ? _self.policyType : policyType // ignore: cast_nullable_to_non_nullable
as String,version: null == version ? _self.version : version // ignore: cast_nullable_to_non_nullable
as String,isDraft: null == isDraft ? _self.isDraft : isDraft // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}


/// @nodoc
mixin _$RegistrationRequirements {

 bool get registrationOpen; int get minimumAge; List<String> get languages; List<PolicyRef> get policies;
/// Create a copy of RegistrationRequirements
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$RegistrationRequirementsCopyWith<RegistrationRequirements> get copyWith => _$RegistrationRequirementsCopyWithImpl<RegistrationRequirements>(this as RegistrationRequirements, _$identity);

  /// Serializes this RegistrationRequirements to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as RegistrationRequirements;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is RegistrationRequirements&&(identical(other.registrationOpen, _this.registrationOpen) || other.registrationOpen == _this.registrationOpen)&&(identical(other.minimumAge, _this.minimumAge) || other.minimumAge == _this.minimumAge)&&const DeepCollectionEquality().equals(other.languages, _this.languages)&&const DeepCollectionEquality().equals(other.policies, _this.policies));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as RegistrationRequirements;
  return Object.hash(runtimeType,_this.registrationOpen,_this.minimumAge,const DeepCollectionEquality().hash(_this.languages),const DeepCollectionEquality().hash(_this.policies));
}

@override
String toString() {
  final _this = this as RegistrationRequirements;
  return 'RegistrationRequirements(registrationOpen: ${_this.registrationOpen}, minimumAge: ${_this.minimumAge}, languages: ${_this.languages}, policies: ${_this.policies})';
}


}

/// @nodoc
abstract mixin class $RegistrationRequirementsCopyWith<$Res>  {
  factory $RegistrationRequirementsCopyWith(RegistrationRequirements value, $Res Function(RegistrationRequirements) _then) = _$RegistrationRequirementsCopyWithImpl;
@useResult
$Res call({
 bool registrationOpen, int minimumAge, List<String> languages, List<PolicyRef> policies
});




}
/// @nodoc
class _$RegistrationRequirementsCopyWithImpl<$Res>
    implements $RegistrationRequirementsCopyWith<$Res> {
  _$RegistrationRequirementsCopyWithImpl(this._self, this._then);

  final RegistrationRequirements _self;
  final $Res Function(RegistrationRequirements) _then;

/// Create a copy of RegistrationRequirements
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? registrationOpen = null,Object? minimumAge = null,Object? languages = null,Object? policies = null,}) {
  return _then(RegistrationRequirements(
registrationOpen: null == registrationOpen ? _self.registrationOpen : registrationOpen // ignore: cast_nullable_to_non_nullable
as bool,minimumAge: null == minimumAge ? _self.minimumAge : minimumAge // ignore: cast_nullable_to_non_nullable
as int,languages: null == languages ? _self.languages : languages // ignore: cast_nullable_to_non_nullable
as List<String>,policies: null == policies ? _self.policies : policies // ignore: cast_nullable_to_non_nullable
as List<PolicyRef>,
  ));
}

}


/// Adds pattern-matching-related methods to [RegistrationRequirements].
extension RegistrationRequirementsPatterns on RegistrationRequirements {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _RegistrationRequirements value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _RegistrationRequirements() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _RegistrationRequirements value)  $default,){
final _that = this;
switch (_that) {
case _RegistrationRequirements():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _RegistrationRequirements value)?  $default,){
final _that = this;
switch (_that) {
case _RegistrationRequirements() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( bool registrationOpen,  int minimumAge,  List<String> languages,  List<PolicyRef> policies)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _RegistrationRequirements() when $default != null:
return $default(_that.registrationOpen,_that.minimumAge,_that.languages,_that.policies);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( bool registrationOpen,  int minimumAge,  List<String> languages,  List<PolicyRef> policies)  $default,) {final _that = this;
switch (_that) {
case _RegistrationRequirements():
return $default(_that.registrationOpen,_that.minimumAge,_that.languages,_that.policies);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( bool registrationOpen,  int minimumAge,  List<String> languages,  List<PolicyRef> policies)?  $default,) {final _that = this;
switch (_that) {
case _RegistrationRequirements() when $default != null:
return $default(_that.registrationOpen,_that.minimumAge,_that.languages,_that.policies);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _RegistrationRequirements implements RegistrationRequirements {
  const _RegistrationRequirements({required this.registrationOpen, this.minimumAge = 18,  List<String> languages = const <String>['en', 'hi', 'hinglish'],  List<PolicyRef> policies = const <PolicyRef>[]}): _languages = languages,_policies = policies;
  factory _RegistrationRequirements.fromJson(Map<String, dynamic> json) => _$RegistrationRequirementsFromJson(json);

@override final  bool registrationOpen;
@override@JsonKey() final  int minimumAge;
 final  List<String> _languages;
@override@JsonKey() List<String> get languages {
  if (_languages is EqualUnmodifiableListView) return _languages;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_languages);
}

 final  List<PolicyRef> _policies;
@override@JsonKey() List<PolicyRef> get policies {
  if (_policies is EqualUnmodifiableListView) return _policies;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_policies);
}


/// Create a copy of RegistrationRequirements
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$RegistrationRequirementsCopyWith<_RegistrationRequirements> get copyWith => __$RegistrationRequirementsCopyWithImpl<_RegistrationRequirements>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$RegistrationRequirementsToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _RegistrationRequirements&&(identical(other.registrationOpen, registrationOpen) || other.registrationOpen == registrationOpen)&&(identical(other.minimumAge, minimumAge) || other.minimumAge == minimumAge)&&const DeepCollectionEquality().equals(other.languages, _languages)&&const DeepCollectionEquality().equals(other.policies, _policies));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,registrationOpen,minimumAge,const DeepCollectionEquality().hash(_languages),const DeepCollectionEquality().hash(_policies));
}

@override
String toString() {
    return 'RegistrationRequirements(registrationOpen: $registrationOpen, minimumAge: $minimumAge, languages: $languages, policies: $policies)';
}


}

/// @nodoc
abstract mixin class _$RegistrationRequirementsCopyWith<$Res> implements $RegistrationRequirementsCopyWith<$Res> {
  factory _$RegistrationRequirementsCopyWith(_RegistrationRequirements value, $Res Function(_RegistrationRequirements) _then) = __$RegistrationRequirementsCopyWithImpl;
@override @useResult
$Res call({
 bool registrationOpen, int minimumAge, List<String> languages, List<PolicyRef> policies
});




}
/// @nodoc
class __$RegistrationRequirementsCopyWithImpl<$Res>
    implements _$RegistrationRequirementsCopyWith<$Res> {
  __$RegistrationRequirementsCopyWithImpl(this._self, this._then);

  final _RegistrationRequirements _self;
  final $Res Function(_RegistrationRequirements) _then;

/// Create a copy of RegistrationRequirements
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? registrationOpen = null,Object? minimumAge = null,Object? languages = null,Object? policies = null,}) {
  return _then(_RegistrationRequirements(
registrationOpen: null == registrationOpen ? _self.registrationOpen : registrationOpen // ignore: cast_nullable_to_non_nullable
as bool,minimumAge: null == minimumAge ? _self.minimumAge : minimumAge // ignore: cast_nullable_to_non_nullable
as int,languages: null == languages ? _self._languages : languages // ignore: cast_nullable_to_non_nullable
as List<String>,policies: null == policies ? _self._policies : policies // ignore: cast_nullable_to_non_nullable
as List<PolicyRef>,
  ));
}


}


/// @nodoc
mixin _$AppInfo {

 String get appEnv; bool get usesFakeProviders; RegistrationRequirements get registration;
/// Create a copy of AppInfo
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AppInfoCopyWith<AppInfo> get copyWith => _$AppInfoCopyWithImpl<AppInfo>(this as AppInfo, _$identity);

  /// Serializes this AppInfo to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as AppInfo;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AppInfo&&(identical(other.appEnv, _this.appEnv) || other.appEnv == _this.appEnv)&&(identical(other.usesFakeProviders, _this.usesFakeProviders) || other.usesFakeProviders == _this.usesFakeProviders)&&(identical(other.registration, _this.registration) || other.registration == _this.registration));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as AppInfo;
  return Object.hash(runtimeType,_this.appEnv,_this.usesFakeProviders,_this.registration);
}

@override
String toString() {
  final _this = this as AppInfo;
  return 'AppInfo(appEnv: ${_this.appEnv}, usesFakeProviders: ${_this.usesFakeProviders}, registration: ${_this.registration})';
}


}

/// @nodoc
abstract mixin class $AppInfoCopyWith<$Res>  {
  factory $AppInfoCopyWith(AppInfo value, $Res Function(AppInfo) _then) = _$AppInfoCopyWithImpl;
@useResult
$Res call({
 String appEnv, bool usesFakeProviders, RegistrationRequirements registration
});


$RegistrationRequirementsCopyWith<$Res> get registration;

}
/// @nodoc
class _$AppInfoCopyWithImpl<$Res>
    implements $AppInfoCopyWith<$Res> {
  _$AppInfoCopyWithImpl(this._self, this._then);

  final AppInfo _self;
  final $Res Function(AppInfo) _then;

/// Create a copy of AppInfo
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? appEnv = null,Object? usesFakeProviders = null,Object? registration = null,}) {
  return _then(AppInfo(
appEnv: null == appEnv ? _self.appEnv : appEnv // ignore: cast_nullable_to_non_nullable
as String,usesFakeProviders: null == usesFakeProviders ? _self.usesFakeProviders : usesFakeProviders // ignore: cast_nullable_to_non_nullable
as bool,registration: null == registration ? _self.registration : registration // ignore: cast_nullable_to_non_nullable
as RegistrationRequirements,
  ));
}
/// Create a copy of AppInfo
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$RegistrationRequirementsCopyWith<$Res> get registration {
  
  return $RegistrationRequirementsCopyWith<$Res>(_self.registration, (value) {
    return _then(_self.copyWith(registration: value));
  });
}
}


/// Adds pattern-matching-related methods to [AppInfo].
extension AppInfoPatterns on AppInfo {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _AppInfo value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _AppInfo() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _AppInfo value)  $default,){
final _that = this;
switch (_that) {
case _AppInfo():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _AppInfo value)?  $default,){
final _that = this;
switch (_that) {
case _AppInfo() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String appEnv,  bool usesFakeProviders,  RegistrationRequirements registration)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _AppInfo() when $default != null:
return $default(_that.appEnv,_that.usesFakeProviders,_that.registration);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String appEnv,  bool usesFakeProviders,  RegistrationRequirements registration)  $default,) {final _that = this;
switch (_that) {
case _AppInfo():
return $default(_that.appEnv,_that.usesFakeProviders,_that.registration);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String appEnv,  bool usesFakeProviders,  RegistrationRequirements registration)?  $default,) {final _that = this;
switch (_that) {
case _AppInfo() when $default != null:
return $default(_that.appEnv,_that.usesFakeProviders,_that.registration);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _AppInfo implements AppInfo {
  const _AppInfo({required this.appEnv, required this.usesFakeProviders, required this.registration});
  factory _AppInfo.fromJson(Map<String, dynamic> json) => _$AppInfoFromJson(json);

@override final  String appEnv;
@override final  bool usesFakeProviders;
@override final  RegistrationRequirements registration;

/// Create a copy of AppInfo
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$AppInfoCopyWith<_AppInfo> get copyWith => __$AppInfoCopyWithImpl<_AppInfo>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$AppInfoToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _AppInfo&&(identical(other.appEnv, appEnv) || other.appEnv == appEnv)&&(identical(other.usesFakeProviders, usesFakeProviders) || other.usesFakeProviders == usesFakeProviders)&&(identical(other.registration, registration) || other.registration == registration));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,appEnv,usesFakeProviders,registration);
}

@override
String toString() {
    return 'AppInfo(appEnv: $appEnv, usesFakeProviders: $usesFakeProviders, registration: $registration)';
}


}

/// @nodoc
abstract mixin class _$AppInfoCopyWith<$Res> implements $AppInfoCopyWith<$Res> {
  factory _$AppInfoCopyWith(_AppInfo value, $Res Function(_AppInfo) _then) = __$AppInfoCopyWithImpl;
@override @useResult
$Res call({
 String appEnv, bool usesFakeProviders, RegistrationRequirements registration
});


@override $RegistrationRequirementsCopyWith<$Res> get registration;

}
/// @nodoc
class __$AppInfoCopyWithImpl<$Res>
    implements _$AppInfoCopyWith<$Res> {
  __$AppInfoCopyWithImpl(this._self, this._then);

  final _AppInfo _self;
  final $Res Function(_AppInfo) _then;

/// Create a copy of AppInfo
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? appEnv = null,Object? usesFakeProviders = null,Object? registration = null,}) {
  return _then(_AppInfo(
appEnv: null == appEnv ? _self.appEnv : appEnv // ignore: cast_nullable_to_non_nullable
as String,usesFakeProviders: null == usesFakeProviders ? _self.usesFakeProviders : usesFakeProviders // ignore: cast_nullable_to_non_nullable
as bool,registration: null == registration ? _self.registration : registration // ignore: cast_nullable_to_non_nullable
as RegistrationRequirements,
  ));
}

/// Create a copy of AppInfo
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$RegistrationRequirementsCopyWith<$Res> get registration {
  
  return $RegistrationRequirementsCopyWith<$Res>(_self.registration, (value) {
    return _then(_self.copyWith(registration: value));
  });
}
}

// dart format on
