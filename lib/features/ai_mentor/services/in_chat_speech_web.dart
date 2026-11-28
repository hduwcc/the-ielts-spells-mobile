import 'dart:js_interop';
import 'dart:js_interop_unsafe';

@JS('window')
external JSObject get _window;

class InChatSpeechPlatform {
  static JSObject? _recognition;

  static bool get isSupported =>
      _window.has('SpeechRecognition') || _window.has('webkitSpeechRecognition');

  static Future<void> start({
    required String locale,
    required void Function(String transcript, bool isFinal) onResult,
    required void Function(String error) onError,
    required void Function() onEnd,
  }) async {
    stop();
    try {
      final ctor = _window.has('SpeechRecognition')
          ? _window['SpeechRecognition'] as JSFunction
          : (_window.has('webkitSpeechRecognition')
              ? _window['webkitSpeechRecognition'] as JSFunction
              : null);
      if (ctor == null) {
        onError('Trình duyệt chưa hỗ trợ thu âm giọng nói trực tiếp.');
        onEnd();
        return;
      }

      final rec = ctor.callAsConstructor<JSObject>();
      _recognition = rec;
      rec['lang'] = locale.toJS;
      rec['continuous'] = true.toJS;
      rec['interimResults'] = true.toJS;

      rec['onresult'] = ((JSObject event) {
        try {
          final results = event['results'] as JSObject;
          final len = (results['length'] as JSNumber).toDartInt;
          final buf = StringBuffer();
          bool anyFinal = false;
          for (int i = 0; i < len; i++) {
            final item = results.callMethod<JSObject?>('item'.toJS, i.toJS);
            if (item == null) continue;
            final alt = item.callMethod<JSObject?>('item'.toJS, 0.toJS);
            if (alt == null) continue;
            final txt = (alt['transcript'] as JSString?)?.toDart ?? '';
            if (txt.isNotEmpty) {
              if (buf.isNotEmpty) buf.write(' ');
              buf.write(txt.trim());
            }
            final fin = (item['isFinal'] as JSBoolean?)?.toDart ?? false;
            if (fin) anyFinal = true;
          }
          onResult(buf.toString().trim(), anyFinal);
        } catch (_) {}
      }).toJS;

      rec['onerror'] = ((JSObject event) {
        final err = (event['error'] as JSString?)?.toDart ?? 'mic_error';
        onError(err == 'not-allowed'
            ? 'Vui lòng cho phép quyền Microphone trên trình duyệt để luyện nói.'
            : 'Không nghe rõ giọng nói ($err). Bạn có thể thử nói lại hoặc gõ bên dưới.');
      }).toJS;

      rec['onend'] = (() {
        _recognition = null;
        onEnd();
      }).toJS;

      rec.callMethod<JSAny?>('start'.toJS);
    } catch (e) {
      _recognition = null;
      onError('Không khởi tạo được micro trình duyệt.');
      onEnd();
    }
  }

  static void stop() {
    try {
      _recognition?.callMethod<JSAny?>('stop'.toJS);
    } catch (_) {}
    _recognition = null;
  }
}
