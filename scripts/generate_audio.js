const fs = require('fs');
const path = require('path');

function createWavBuffer(samples, sampleRate = 44100) {
  const numChannels = 1;
  const bytesPerSample = 2;
  const blockAlign = numChannels * bytesPerSample;
  const byteRate = sampleRate * blockAlign;
  const dataSize = samples.length * bytesPerSample;
  const buffer = Buffer.alloc(44 + dataSize);

  // RIFF header
  buffer.write('RIFF', 0);
  buffer.writeUInt32LE(36 + dataSize, 4);
  buffer.write('WAVE', 8);

  // fmt chunk
  buffer.write('fmt ', 12);
  buffer.writeUInt32LE(16, 16);
  buffer.writeUInt16LE(1, 20); // PCM
  buffer.writeUInt16LE(numChannels, 22);
  buffer.writeUInt32LE(sampleRate, 24);
  buffer.writeUInt32LE(byteRate, 28);
  buffer.writeUInt16LE(blockAlign, 32);
  buffer.writeUInt16LE(16, 34); // 16-bit

  // data chunk
  buffer.write('data', 36);
  buffer.writeUInt32LE(dataSize, 40);

  for (let i = 0; i < samples.length; i++) {
    const s = Math.max(-1, Math.min(1, samples[i]));
    const intVal = s < 0 ? s * 0x8000 : s * 0x7FFF;
    buffer.writeInt16LE(Math.floor(intVal), 44 + i * 2);
  }
  return buffer;
}

const sampleRate = 44100;
const audioDir = path.resolve(__dirname, '..', 'assets', 'audio');

if (!fs.existsSync(audioDir)) {
  fs.mkdirSync(audioDir, { recursive: true });
}

// 1. combo_hit: 0.15s pleasant ding / pop
const comboDuration = 0.15;
const comboSamples = new Float32Array(Math.floor(sampleRate * comboDuration));
for (let i = 0; i < comboSamples.length; i++) {
  const t = i / sampleRate;
  const freq = 600 + 400 * (1 - t / comboDuration);
  const env = Math.exp(-t * 22);
  comboSamples[i] = Math.sin(2 * Math.PI * freq * t) * env * 0.7;
}

// 2. success: 0.45s 4-note ascending chime
const successDuration = 0.45;
const successSamples = new Float32Array(Math.floor(sampleRate * successDuration));
const notes = [523.25, 659.25, 783.99, 1046.50];
const noteLen = successDuration / 4;
for (let i = 0; i < successSamples.length; i++) {
  const t = i / sampleRate;
  const noteIdx = Math.min(3, Math.floor(t / noteLen));
  const tInNote = t - noteIdx * noteLen;
  const freq = notes[noteIdx];
  const env = Math.exp(-tInNote * 8) * (1 - Math.exp(-tInNote * 100));
  const wave = Math.sin(2 * Math.PI * freq * t) + 0.3 * Math.sin(4 * Math.PI * freq * t);
  successSamples[i] = wave * env * 0.5;
}

// 3. error: 0.25s subtle low double buzz
const errorDuration = 0.25;
const errorSamples = new Float32Array(Math.floor(sampleRate * errorDuration));
for (let i = 0; i < errorSamples.length; i++) {
  const t = i / sampleRate;
  const isFirst = t < 0.1;
  const isSecond = t > 0.12 && t < 0.22;
  const active = isFirst || isSecond;
  const tBuzz = isFirst ? t : (t - 0.12);
  const env = active ? Math.exp(-tBuzz * 15) : 0;
  const freq = isFirst ? 220 : 180;
  errorSamples[i] = Math.sin(2 * Math.PI * freq * t) * env * 0.5;
}

// 4. level_up: 0.8s triumphant fanfare
const lvlDuration = 0.8;
const lvlSamples = new Float32Array(Math.floor(sampleRate * lvlDuration));
for (let i = 0; i < lvlSamples.length; i++) {
  const t = i / sampleRate;
  let freq1 = 523.25, freq2 = 659.25, freq3 = 1046.50;
  if (t < 0.18) { freq1 = 523.25; freq2 = 659.25; freq3 = 783.99; }
  else if (t < 0.36) { freq1 = 587.33; freq2 = 783.99; freq3 = 880.00; }
  else { freq1 = 659.25; freq2 = 783.99; freq3 = 1046.50; }
  const env = t < 0.36 ? Math.exp(-(t % 0.18) * 6) : Math.exp(-(t - 0.36) * 4);
  const wave = Math.sin(2 * Math.PI * freq1 * t) * 0.35 +
               Math.sin(2 * Math.PI * freq2 * t) * 0.25 +
               Math.sin(2 * Math.PI * freq3 * t) * 0.25;
  lvlSamples[i] = wave * env * 0.7;
}

const wavCombo = createWavBuffer(comboSamples);
const wavSuccess = createWavBuffer(successSamples);
const wavError = createWavBuffer(errorSamples);
const wavLevelUp = createWavBuffer(lvlSamples);

// Write .wav files
fs.writeFileSync(path.join(audioDir, 'combo_hit.wav'), wavCombo);
fs.writeFileSync(path.join(audioDir, 'success.wav'), wavSuccess);
fs.writeFileSync(path.join(audioDir, 'error.wav'), wavError);
fs.writeFileSync(path.join(audioDir, 'level_up.wav'), wavLevelUp);

console.log('Audio files written to:', audioDir);
