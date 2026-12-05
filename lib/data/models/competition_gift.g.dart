// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'competition_gift.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_$CompetitionGiftImpl _$$CompetitionGiftImplFromJson(
        Map<String, dynamic> json) =>
    _$CompetitionGiftImpl(
      rank: (json['rank'] as num).toInt(),
      title: json['title'] as String,
      description: json['description'] as String?,
      photoUrl: json['photo_url'] as String?,
      estimatedValue: (json['estimated_value'] as num?)?.toDouble(),
      cashAlternative: (json['cash_alternative'] as num?)?.toDouble(),
    );

Map<String, dynamic> _$$CompetitionGiftImplToJson(
        _$CompetitionGiftImpl instance) =>
    <String, dynamic>{
      'rank': instance.rank,
      'title': instance.title,
      if (instance.description case final value?) 'description': value,
      if (instance.photoUrl case final value?) 'photo_url': value,
      if (instance.estimatedValue case final value?) 'estimated_value': value,
      if (instance.cashAlternative case final value?) 'cash_alternative': value,
    };
