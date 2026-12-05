// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'competition_gift.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

T _$identity<T>(T value) => value;

final _privateConstructorUsedError = UnsupportedError(
    'It seems like you constructed your class using `MyClass._()`. This constructor is only meant to be used by freezed and you are not supposed to need it nor use it.\nPlease check the documentation here for more information: https://github.com/rrousselGit/freezed#adding-getters-and-methods-to-our-models');

CompetitionGift _$CompetitionGiftFromJson(Map<String, dynamic> json) {
  return _CompetitionGift.fromJson(json);
}

/// @nodoc
mixin _$CompetitionGift {
  int get rank => throw _privateConstructorUsedError;
  String get title => throw _privateConstructorUsedError;
  String? get description => throw _privateConstructorUsedError;
  String? get photoUrl => throw _privateConstructorUsedError;
  double? get estimatedValue => throw _privateConstructorUsedError;
  double? get cashAlternative => throw _privateConstructorUsedError;

  /// Serializes this CompetitionGift to a JSON map.
  Map<String, dynamic> toJson() => throw _privateConstructorUsedError;

  /// Create a copy of CompetitionGift
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  $CompetitionGiftCopyWith<CompetitionGift> get copyWith =>
      throw _privateConstructorUsedError;
}

/// @nodoc
abstract class $CompetitionGiftCopyWith<$Res> {
  factory $CompetitionGiftCopyWith(
          CompetitionGift value, $Res Function(CompetitionGift) then) =
      _$CompetitionGiftCopyWithImpl<$Res, CompetitionGift>;
  @useResult
  $Res call(
      {int rank,
      String title,
      String? description,
      String? photoUrl,
      double? estimatedValue,
      double? cashAlternative});
}

/// @nodoc
class _$CompetitionGiftCopyWithImpl<$Res, $Val extends CompetitionGift>
    implements $CompetitionGiftCopyWith<$Res> {
  _$CompetitionGiftCopyWithImpl(this._value, this._then);

  // ignore: unused_field
  final $Val _value;
  // ignore: unused_field
  final $Res Function($Val) _then;

  /// Create a copy of CompetitionGift
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? rank = null,
    Object? title = null,
    Object? description = freezed,
    Object? photoUrl = freezed,
    Object? estimatedValue = freezed,
    Object? cashAlternative = freezed,
  }) {
    return _then(_value.copyWith(
      rank: null == rank
          ? _value.rank
          : rank // ignore: cast_nullable_to_non_nullable
              as int,
      title: null == title
          ? _value.title
          : title // ignore: cast_nullable_to_non_nullable
              as String,
      description: freezed == description
          ? _value.description
          : description // ignore: cast_nullable_to_non_nullable
              as String?,
      photoUrl: freezed == photoUrl
          ? _value.photoUrl
          : photoUrl // ignore: cast_nullable_to_non_nullable
              as String?,
      estimatedValue: freezed == estimatedValue
          ? _value.estimatedValue
          : estimatedValue // ignore: cast_nullable_to_non_nullable
              as double?,
      cashAlternative: freezed == cashAlternative
          ? _value.cashAlternative
          : cashAlternative // ignore: cast_nullable_to_non_nullable
              as double?,
    ) as $Val);
  }
}

/// @nodoc
abstract class _$$CompetitionGiftImplCopyWith<$Res>
    implements $CompetitionGiftCopyWith<$Res> {
  factory _$$CompetitionGiftImplCopyWith(_$CompetitionGiftImpl value,
          $Res Function(_$CompetitionGiftImpl) then) =
      __$$CompetitionGiftImplCopyWithImpl<$Res>;
  @override
  @useResult
  $Res call(
      {int rank,
      String title,
      String? description,
      String? photoUrl,
      double? estimatedValue,
      double? cashAlternative});
}

/// @nodoc
class __$$CompetitionGiftImplCopyWithImpl<$Res>
    extends _$CompetitionGiftCopyWithImpl<$Res, _$CompetitionGiftImpl>
    implements _$$CompetitionGiftImplCopyWith<$Res> {
  __$$CompetitionGiftImplCopyWithImpl(
      _$CompetitionGiftImpl _value, $Res Function(_$CompetitionGiftImpl) _then)
      : super(_value, _then);

  /// Create a copy of CompetitionGift
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? rank = null,
    Object? title = null,
    Object? description = freezed,
    Object? photoUrl = freezed,
    Object? estimatedValue = freezed,
    Object? cashAlternative = freezed,
  }) {
    return _then(_$CompetitionGiftImpl(
      rank: null == rank
          ? _value.rank
          : rank // ignore: cast_nullable_to_non_nullable
              as int,
      title: null == title
          ? _value.title
          : title // ignore: cast_nullable_to_non_nullable
              as String,
      description: freezed == description
          ? _value.description
          : description // ignore: cast_nullable_to_non_nullable
              as String?,
      photoUrl: freezed == photoUrl
          ? _value.photoUrl
          : photoUrl // ignore: cast_nullable_to_non_nullable
              as String?,
      estimatedValue: freezed == estimatedValue
          ? _value.estimatedValue
          : estimatedValue // ignore: cast_nullable_to_non_nullable
              as double?,
      cashAlternative: freezed == cashAlternative
          ? _value.cashAlternative
          : cashAlternative // ignore: cast_nullable_to_non_nullable
              as double?,
    ));
  }
}

/// @nodoc
@JsonSerializable()
class _$CompetitionGiftImpl extends _CompetitionGift {
  const _$CompetitionGiftImpl(
      {required this.rank,
      required this.title,
      this.description,
      this.photoUrl,
      this.estimatedValue,
      this.cashAlternative})
      : super._();

  factory _$CompetitionGiftImpl.fromJson(Map<String, dynamic> json) =>
      _$$CompetitionGiftImplFromJson(json);

  @override
  final int rank;
  @override
  final String title;
  @override
  final String? description;
  @override
  final String? photoUrl;
  @override
  final double? estimatedValue;
  @override
  final double? cashAlternative;

  @override
  String toString() {
    return 'CompetitionGift(rank: $rank, title: $title, description: $description, photoUrl: $photoUrl, estimatedValue: $estimatedValue, cashAlternative: $cashAlternative)';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _$CompetitionGiftImpl &&
            (identical(other.rank, rank) || other.rank == rank) &&
            (identical(other.title, title) || other.title == title) &&
            (identical(other.description, description) ||
                other.description == description) &&
            (identical(other.photoUrl, photoUrl) ||
                other.photoUrl == photoUrl) &&
            (identical(other.estimatedValue, estimatedValue) ||
                other.estimatedValue == estimatedValue) &&
            (identical(other.cashAlternative, cashAlternative) ||
                other.cashAlternative == cashAlternative));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode => Object.hash(runtimeType, rank, title, description,
      photoUrl, estimatedValue, cashAlternative);

  /// Create a copy of CompetitionGift
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  @pragma('vm:prefer-inline')
  _$$CompetitionGiftImplCopyWith<_$CompetitionGiftImpl> get copyWith =>
      __$$CompetitionGiftImplCopyWithImpl<_$CompetitionGiftImpl>(
          this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$$CompetitionGiftImplToJson(
      this,
    );
  }
}

abstract class _CompetitionGift extends CompetitionGift {
  const factory _CompetitionGift(
      {required final int rank,
      required final String title,
      final String? description,
      final String? photoUrl,
      final double? estimatedValue,
      final double? cashAlternative}) = _$CompetitionGiftImpl;
  const _CompetitionGift._() : super._();

  factory _CompetitionGift.fromJson(Map<String, dynamic> json) =
      _$CompetitionGiftImpl.fromJson;

  @override
  int get rank;
  @override
  String get title;
  @override
  String? get description;
  @override
  String? get photoUrl;
  @override
  double? get estimatedValue;
  @override
  double? get cashAlternative;

  /// Create a copy of CompetitionGift
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  _$$CompetitionGiftImplCopyWith<_$CompetitionGiftImpl> get copyWith =>
      throw _privateConstructorUsedError;
}
