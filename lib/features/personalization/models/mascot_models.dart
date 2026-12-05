import 'package:flutter/material.dart';

enum MascotKind { dragon, owl }

enum MascotAccent { us, uk }

enum MascotPose {
  idle,
  greeting,
  thinking,
  speaking,
  reading,
  writing,
  ieltsListening,
  encouraging,
  celebration,
  teacher,
}

extension MascotKindExtension on MascotKind {
  String get wireValue => this == MascotKind.dragon ? 'DRAGON' : 'OWL';

  String get displayName => this == MascotKind.dragon ? 'Ignis' : 'Spellie';

  String get speciesLabel =>
      this == MascotKind.dragon ? 'Rồng lửa Ignis' : 'Cú tri thức Spellie';

  String get genderLabel =>
      this == MascotKind.dragon ? 'Giọng Nam' : 'Giọng Nữ';

  bool get isMaleVoice => this == MascotKind.dragon;

  String voiceDescriptionFor(MascotAccent accent) =>
      '$genderLabel • ${accent.label}';

  String get tagline => this == MascotKind.dragon
      ? 'Rồng lửa giọng Nam (US/UK): Mạnh mẽ, truyền lửa luyện phản xạ & IELTS Speaking.'
      : 'Cú tri thức giọng Nữ (US/UK): Thông thái, tận tâm giải thích ngữ pháp & đọc hiểu.';

  Color get accentColor => this == MascotKind.dragon
      ? const Color(0xFF2563EB)
      : const Color(0xFFD6336C);

  Color get subtleBg => this == MascotKind.dragon
      ? const Color(0xFFEFF6FF)
      : const Color(0xFFFFF0F3);

  static MascotKind fromWire(String? raw) {
    return (raw ?? '').toUpperCase() == 'DRAGON'
        ? MascotKind.dragon
        : MascotKind.owl;
  }
}

extension MascotAccentExtension on MascotAccent {
  String get wireValue => this == MascotAccent.uk ? 'UK' : 'US';

  String get shortLabel => wireValue;

  String get label =>
      this == MascotAccent.uk ? 'Anh – Anh (UK)' : 'Anh – Mỹ (US)';

  String get ttsLocale => this == MascotAccent.uk ? 'en-GB' : 'en-US';

  static MascotAccent fromWire(String? raw) {
    return (raw ?? '').toUpperCase() == 'UK'
        ? MascotAccent.uk
        : MascotAccent.us;
  }
}

class MascotAssets {
  static const outfitIds = <String>{
    'SCHOLAR_HAT',
    'FLAME_CAPE',
    'CYBER_VISOR',
    'ACADEMIC_QUILL',
    'CROWN_85',
    'WING_AURA',
    'STAR_STAFF',
    'ARCHMAGE_ROBE',
  };

  static const wardrobePoses = <MascotPose>[
    MascotPose.idle,
    MascotPose.greeting,
    MascotPose.thinking,
    MascotPose.teacher,
    MascotPose.reading,
    MascotPose.writing,
    MascotPose.ieltsListening,
    MascotPose.encouraging,
    MascotPose.celebration,
  ];

  static String poseFileName(MascotKind kind, MascotPose pose) =>
      switch (pose) {
        MascotPose.teacher ||
        MascotPose.speaking =>
          kind == MascotKind.owl ? 'teacher' : 'speaking',
        MascotPose.ieltsListening => 'ielts_listening',
        _ => pose.name,
      };

  static String pathFor(MascotKind kind, MascotPose pose, {String? outfitId}) {
    if (outfitIds.contains(outfitId)) {
      return 'assets/mascots/equipped/${outfitId!.toLowerCase()}_${kind.name}_${poseFileName(kind, pose)}.webp';
    }
    if (kind == MascotKind.dragon) {
      switch (pose) {
        case MascotPose.idle:
          return 'assets/mascots/dragon/spellie_dragon_idle.webp';
        case MascotPose.greeting:
          return 'assets/mascots/dragon/spellie_dragon_greeting.webp';
        case MascotPose.thinking:
          return 'assets/mascots/dragon/spellie_dragon_thinking.webp';
        case MascotPose.speaking:
        case MascotPose.teacher:
          return 'assets/mascots/dragon/spellie_dragon_speaking.webp';
        case MascotPose.reading:
          return 'assets/mascots/dragon/spellie_dragon_reading.webp';
        case MascotPose.writing:
          return 'assets/mascots/dragon/spellie_dragon_writing.webp';
        case MascotPose.ieltsListening:
          return 'assets/mascots/dragon/spellie_dragon_ielts_listening.webp';
        case MascotPose.encouraging:
          return 'assets/mascots/dragon/spellie_dragon_encouraging.webp';
        case MascotPose.celebration:
          return 'assets/mascots/dragon/spellie_dragon_celebration.webp';
      }
    }

    // Owl asset pack maps speaking -> teacher (no dedicated owl_speaking pose in V2 pack)
    switch (pose) {
      case MascotPose.idle:
        return 'assets/mascots/owl/spellie_owl_idle.webp';
      case MascotPose.greeting:
        return 'assets/mascots/owl/spellie_owl_greeting.webp';
      case MascotPose.thinking:
        return 'assets/mascots/owl/spellie_owl_thinking.webp';
      case MascotPose.speaking:
      case MascotPose.teacher:
        return 'assets/mascots/owl/spellie_owl_teacher.webp';
      case MascotPose.reading:
        return 'assets/mascots/owl/spellie_owl_reading.webp';
      case MascotPose.writing:
        return 'assets/mascots/owl/spellie_owl_writing.webp';
      case MascotPose.ieltsListening:
        return 'assets/mascots/owl/spellie_owl_ielts_listening.webp';
      case MascotPose.encouraging:
        return 'assets/mascots/owl/spellie_owl_encouraging.webp';
      case MascotPose.celebration:
        return 'assets/mascots/owl/spellie_owl_celebration.webp';
    }
  }
}
