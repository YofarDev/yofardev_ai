/// The names of the face numbers the UI lab edits by hand, one per
/// `ActionUnits` / `ActionUnitSides` field, and their ranges.
///
/// The names written into `stage.riv` are in `ghibli_stage_contract.dart`.
library;

abstract final class AvatarRiveContract {
  // FACS-lite action units (all 0..1, additive), the speech mouth extras, head
  // roll and breath.
  static const String propAuBrowInnerUp = 'auBrowInnerUp';
  static const String propAuBrowOuterUp = 'auBrowOuterUp';
  static const String propAuBrowLower = 'auBrowLower';
  static const String propAuLidTighten = 'auLidTighten';
  static const String propAuUpperLidRaise = 'auUpperLidRaise';
  static const String propAuCheekRaise = 'auCheekRaise';
  static const String propAuNoseWrinkle = 'auNoseWrinkle';
  static const String propAuLipCornerPull = 'auLipCornerPull';
  static const String propAuLipCornerDepress = 'auLipCornerDepress';
  static const String propAuLipStretch = 'auLipStretch';
  static const String propAuLipPucker = 'auLipPucker';
  static const String propAuLipPress = 'auLipPress';
  static const String propAuJawDrop = 'auJawDrop';
  static const String propAuDimpler = 'auDimpler';
  static const String propLipTuck = 'lipTuck';
  static const String propTongueUp = 'tongueUp';
  static const String propRoll = 'roll';
  static const String propBreath = 'breath';

  /// The 14 action-unit numbers, in `ActionUnits` field order.
  static const List<String> actionUnitProps = <String>[
    propAuBrowInnerUp,
    propAuBrowOuterUp,
    propAuBrowLower,
    propAuLidTighten,
    propAuUpperLidRaise,
    propAuCheekRaise,
    propAuNoseWrinkle,
    propAuLipCornerPull,
    propAuLipCornerDepress,
    propAuLipStretch,
    propAuLipPucker,
    propAuLipPress,
    propAuJawDrop,
    propAuDimpler,
  ];

  // Signed per-side offsets (−1..1) for seven AUs, added to the
  // symmetric AU on the viewer's left (`L`) or right (`R`) side.
  static const String propAuBrowInnerUpL = 'auBrowInnerUpL';
  static const String propAuBrowInnerUpR = 'auBrowInnerUpR';
  static const String propAuBrowOuterUpL = 'auBrowOuterUpL';
  static const String propAuBrowOuterUpR = 'auBrowOuterUpR';
  static const String propAuBrowLowerL = 'auBrowLowerL';
  static const String propAuBrowLowerR = 'auBrowLowerR';
  static const String propAuLidTightenL = 'auLidTightenL';
  static const String propAuLidTightenR = 'auLidTightenR';
  static const String propAuCheekRaiseL = 'auCheekRaiseL';
  static const String propAuCheekRaiseR = 'auCheekRaiseR';
  static const String propAuLipCornerPullL = 'auLipCornerPullL';
  static const String propAuLipCornerPullR = 'auLipCornerPullR';
  static const String propAuLipCornerDepressL = 'auLipCornerDepressL';
  static const String propAuLipCornerDepressR = 'auLipCornerDepressR';

  /// The 7 viewer's-left offsets, in `ActionUnitSides` field order.
  static const List<String> actionUnitLeftProps = <String>[
    propAuBrowInnerUpL,
    propAuBrowOuterUpL,
    propAuBrowLowerL,
    propAuLidTightenL,
    propAuCheekRaiseL,
    propAuLipCornerPullL,
    propAuLipCornerDepressL,
  ];

  /// The 7 viewer's-right offsets, in `ActionUnitSides` field order.
  static const List<String> actionUnitRightProps = <String>[
    propAuBrowInnerUpR,
    propAuBrowOuterUpR,
    propAuBrowLowerR,
    propAuLidTightenR,
    propAuCheekRaiseR,
    propAuLipCornerPullR,
    propAuLipCornerDepressR,
  ];

  /// All 14 side offsets: the left ones, then the right ones.
  static const List<String> actionUnitSideProps = <String>[
    ...actionUnitLeftProps,
    ...actionUnitRightProps,
  ];

  /// Range of every `au*` number, `lipTuck`, `tongueUp` and `breath`.
  static const double faceMin = 0;
  static const double faceMax = 1;

  /// Range of `roll` and of the `au<Name>L` / `au<Name>R` side offsets.
  static const double sideMin = -1;
  static const double sideMax = 1;
}
