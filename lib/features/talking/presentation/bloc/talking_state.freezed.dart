// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'talking_state.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$TalkingState {

 MouthState get mouthState;
/// Create a copy of TalkingState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TalkingStateCopyWith<TalkingState> get copyWith => _$TalkingStateCopyWithImpl<TalkingState>(this as TalkingState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as TalkingState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TalkingState&&(identical(other.mouthState, _this.mouthState) || other.mouthState == _this.mouthState));
}


@override
int get hashCode {
  final _this = this as TalkingState;
  return Object.hash(runtimeType,_this.mouthState);
}

@override
String toString() {
  final _this = this as TalkingState;
  return 'TalkingState(mouthState: ${_this.mouthState})';
}


}

/// @nodoc
abstract mixin class $TalkingStateCopyWith<$Res>  {
  factory $TalkingStateCopyWith(TalkingState value, $Res Function(TalkingState) _then) = _$TalkingStateCopyWithImpl;
@useResult
$Res call({
 MouthState mouthState
});




}
/// @nodoc
class _$TalkingStateCopyWithImpl<$Res>
    implements $TalkingStateCopyWith<$Res> {
  _$TalkingStateCopyWithImpl(this._self, this._then);

  final TalkingState _self;
  final $Res Function(TalkingState) _then;

/// Create a copy of TalkingState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? mouthState = null,}) {
  return _then(_self.copyWith(
mouthState: null == mouthState ? _self.mouthState : mouthState // ignore: cast_nullable_to_non_nullable
as MouthState,
  ));
}

}


/// Adds pattern-matching-related methods to [TalkingState].
extension TalkingStatePatterns on TalkingState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>({TResult Function( IdleState value)?  idle,TResult Function( GeneratingState value)?  generating,TResult Function( SpeakingState value)?  speaking,required TResult orElse(),}){
final _that = this;
switch (_that) {
case IdleState() when idle != null:
return idle(_that);case GeneratingState() when generating != null:
return generating(_that);case SpeakingState() when speaking != null:
return speaking(_that);case _:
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

@optionalTypeArgs TResult map<TResult extends Object?>({required TResult Function( IdleState value)  idle,required TResult Function( GeneratingState value)  generating,required TResult Function( SpeakingState value)  speaking,}){
final _that = this;
switch (_that) {
case IdleState():
return idle(_that);case GeneratingState():
return generating(_that);case SpeakingState():
return speaking(_that);}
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>({TResult? Function( IdleState value)?  idle,TResult? Function( GeneratingState value)?  generating,TResult? Function( SpeakingState value)?  speaking,}){
final _that = this;
switch (_that) {
case IdleState() when idle != null:
return idle(_that);case GeneratingState() when generating != null:
return generating(_that);case SpeakingState() when speaking != null:
return speaking(_that);case _:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>({TResult Function( MouthState mouthState)?  idle,TResult Function( MouthState mouthState)?  generating,TResult Function( MouthState mouthState)?  speaking,required TResult orElse(),}) {final _that = this;
switch (_that) {
case IdleState() when idle != null:
return idle(_that.mouthState);case GeneratingState() when generating != null:
return generating(_that.mouthState);case SpeakingState() when speaking != null:
return speaking(_that.mouthState);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>({required TResult Function( MouthState mouthState)  idle,required TResult Function( MouthState mouthState)  generating,required TResult Function( MouthState mouthState)  speaking,}) {final _that = this;
switch (_that) {
case IdleState():
return idle(_that.mouthState);case GeneratingState():
return generating(_that.mouthState);case SpeakingState():
return speaking(_that.mouthState);}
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>({TResult? Function( MouthState mouthState)?  idle,TResult? Function( MouthState mouthState)?  generating,TResult? Function( MouthState mouthState)?  speaking,}) {final _that = this;
switch (_that) {
case IdleState() when idle != null:
return idle(_that.mouthState);case GeneratingState() when generating != null:
return generating(_that.mouthState);case SpeakingState() when speaking != null:
return speaking(_that.mouthState);case _:
  return null;

}
}

}

/// @nodoc


class IdleState implements TalkingState {
  const IdleState([this.mouthState = MouthState.closed]);
  

@override@JsonKey() final  MouthState mouthState;

/// Create a copy of TalkingState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$IdleStateCopyWith<IdleState> get copyWith => _$IdleStateCopyWithImpl<IdleState>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is IdleState&&(identical(other.mouthState, mouthState) || other.mouthState == mouthState));
}


@override
int get hashCode {
    return Object.hash(runtimeType,mouthState);
}

@override
String toString() {
    return 'TalkingState.idle(mouthState: $mouthState)';
}


}

/// @nodoc
abstract mixin class $IdleStateCopyWith<$Res> implements $TalkingStateCopyWith<$Res> {
  factory $IdleStateCopyWith(IdleState value, $Res Function(IdleState) _then) = _$IdleStateCopyWithImpl;
@override @useResult
$Res call({
 MouthState mouthState
});




}
/// @nodoc
class _$IdleStateCopyWithImpl<$Res>
    implements $IdleStateCopyWith<$Res> {
  _$IdleStateCopyWithImpl(this._self, this._then);

  final IdleState _self;
  final $Res Function(IdleState) _then;

/// Create a copy of TalkingState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? mouthState = null,}) {
  return _then(IdleState(
null == mouthState ? _self.mouthState : mouthState // ignore: cast_nullable_to_non_nullable
as MouthState,
  ));
}


}

/// @nodoc


class GeneratingState implements TalkingState {
  const GeneratingState([this.mouthState = MouthState.closed]);
  

@override@JsonKey() final  MouthState mouthState;

/// Create a copy of TalkingState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$GeneratingStateCopyWith<GeneratingState> get copyWith => _$GeneratingStateCopyWithImpl<GeneratingState>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is GeneratingState&&(identical(other.mouthState, mouthState) || other.mouthState == mouthState));
}


@override
int get hashCode {
    return Object.hash(runtimeType,mouthState);
}

@override
String toString() {
    return 'TalkingState.generating(mouthState: $mouthState)';
}


}

/// @nodoc
abstract mixin class $GeneratingStateCopyWith<$Res> implements $TalkingStateCopyWith<$Res> {
  factory $GeneratingStateCopyWith(GeneratingState value, $Res Function(GeneratingState) _then) = _$GeneratingStateCopyWithImpl;
@override @useResult
$Res call({
 MouthState mouthState
});




}
/// @nodoc
class _$GeneratingStateCopyWithImpl<$Res>
    implements $GeneratingStateCopyWith<$Res> {
  _$GeneratingStateCopyWithImpl(this._self, this._then);

  final GeneratingState _self;
  final $Res Function(GeneratingState) _then;

/// Create a copy of TalkingState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? mouthState = null,}) {
  return _then(GeneratingState(
null == mouthState ? _self.mouthState : mouthState // ignore: cast_nullable_to_non_nullable
as MouthState,
  ));
}


}

/// @nodoc


class SpeakingState implements TalkingState {
  const SpeakingState([this.mouthState = MouthState.closed]);
  

@override@JsonKey() final  MouthState mouthState;

/// Create a copy of TalkingState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SpeakingStateCopyWith<SpeakingState> get copyWith => _$SpeakingStateCopyWithImpl<SpeakingState>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is SpeakingState&&(identical(other.mouthState, mouthState) || other.mouthState == mouthState));
}


@override
int get hashCode {
    return Object.hash(runtimeType,mouthState);
}

@override
String toString() {
    return 'TalkingState.speaking(mouthState: $mouthState)';
}


}

/// @nodoc
abstract mixin class $SpeakingStateCopyWith<$Res> implements $TalkingStateCopyWith<$Res> {
  factory $SpeakingStateCopyWith(SpeakingState value, $Res Function(SpeakingState) _then) = _$SpeakingStateCopyWithImpl;
@override @useResult
$Res call({
 MouthState mouthState
});




}
/// @nodoc
class _$SpeakingStateCopyWithImpl<$Res>
    implements $SpeakingStateCopyWith<$Res> {
  _$SpeakingStateCopyWithImpl(this._self, this._then);

  final SpeakingState _self;
  final $Res Function(SpeakingState) _then;

/// Create a copy of TalkingState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? mouthState = null,}) {
  return _then(SpeakingState(
null == mouthState ? _self.mouthState : mouthState // ignore: cast_nullable_to_non_nullable
as MouthState,
  ));
}


}

// dart format on
