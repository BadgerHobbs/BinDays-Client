// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'notice.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Notice _$NoticeFromJson(Map<String, dynamic> json) => Notice(
  text: json['text'] as String,
  url: json['url'] as String,
  from: _optionalDateFromJson(json['from'] as String?),
  until: _dateFromJson(json['until'] as String),
);

Map<String, dynamic> _$NoticeToJson(Notice instance) => <String, dynamic>{
  'text': instance.text,
  'url': instance.url,
  'from': _optionalDateToJson(instance.from),
  'until': _dateToJson(instance.until),
};
