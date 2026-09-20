#!/usr/bin/env python3
"""Independent AVS920D001 frame-ID/PCM oracle. Requires ffmpeg/ffprobe, no Python packages."""
import argparse
import array
from fractions import Fraction
import json
import math
from pathlib import Path
import subprocess
import sys
import wave

WIDTH, HEIGHT = 320, 180


def run(*args):
    subprocess.run(args, check=True, stdout=subprocess.DEVNULL)


def frame_bytes(number):
    pixels = bytearray([64]) * (WIDTH * HEIGHT)
    # Top-of-frame barcode stays clear of bottom subtitles. Two reference cells
    # make black/white levels independent of range conversion during encoding.
    bits = [0, 1] + [(number >> bit) & 1 for bit in range(20)]
    for bit, value in enumerate(bits):
        for y in range(8, 32):
            start = y * WIDTH + 16 + bit * 12
            pixels[start:start + 12] = bytes([224 if value else 32]) * 12
    if number % 60 == 0:
        for y in range(48, 80):
            pixels[y * WIDTH:(y + 1) * WIDTH] = bytes([224]) * WIDTH
    return pixels


def generate(args):
    out = Path(args.directory)
    out.mkdir(parents=True, exist_ok=True)
    rate = Fraction(args.fps)
    count = 76074 if args.long else args.frames
    cut_start, cut_end = (42107, 43237) if args.long else (2107, 3237)
    if count <= cut_end:
        raise ValueError('Fixture must extend beyond the deletion')
    sample_rate = args.sample_rate
    samples = round(Fraction(count, 1) / rate * sample_rate)
    pcm = array.array('h', [0]) * samples
    events = []
    for frame in ([] if args.silent else range(60, count - 1, 60)):
        start = round(Fraction(frame, 1) / rate * sample_rate)
        events.append({'frame': frame, 'sample': start})
        for i in range(min(sample_rate // 100, samples - start)):
            pcm[start + i] = round(18000 * math.sin(2 * math.pi * 1000 * i / sample_rate))
    wav = out / 'pulses.wav'
    if sys.byteorder != 'little':
        pcm.byteswap()
    with wave.open(str(wav), 'wb') as f:
        f.setparams((1, 2, sample_rate, 0, 'NONE', 'not compressed'))
        f.writeframes(pcm.tobytes())
    del pcm
    command = ['ffmpeg', '-v', 'error', '-y', '-f', 'rawvideo', '-pix_fmt', 'gray',
               '-s', f'{WIDTH}x{HEIGHT}', '-r', str(rate), '-i', 'pipe:0', '-i', str(wav),
               '-c:v', 'libx265', '-preset', 'ultrafast', '-x265-params', 'log-level=error:pools=2',
               '-crf', '12', '-pix_fmt', 'yuv420p10le', '-tag:v', 'hvc1',
               '-c:a', 'aac', '-b:a', '128k', '-video_track_timescale', str(rate.numerator),
               str(out / 'source.mov')]
    process = subprocess.Popen(command, stdin=subprocess.PIPE)
    try:
        for frame in range(count):
            process.stdin.write(frame_bytes(frame))
    finally:
        process.stdin.close()
    if process.wait():
        raise RuntimeError('fixture encoding failed')
    # Independent FFmpeg edit: video is cut by frame index, audio by nearest
    # source sample, with no dependency on the app's quantization code.
    a, b = (round(Fraction(x, 1) / rate * sample_rate) for x in (cut_start, cut_end))
    filters = (f'[0:v]split[v0][v1];[v0]trim=end_frame={cut_start},setpts=PTS-STARTPTS[v2];'
               f'[v1]trim=start_frame={cut_end},setpts=PTS-STARTPTS[v3];'
               '[v2][v3]concat=n=2:v=1:a=0[v];'
               f'[0:a]asplit[a0][a1];[a0]atrim=end_sample={a},asetpts=PTS-STARTPTS[a2];'
               f'[a1]atrim=start_sample={b},asetpts=PTS-STARTPTS[a3];'
               '[a2][a3]concat=n=2:v=0:a=1[a]')
    run('ffmpeg', '-v', 'error', '-y', '-i', str(out / 'source.mov'), '-filter_complex', filters,
        '-map', '[v]', '-map', '[a]', '-r', str(rate), '-c:v', 'libx265', '-preset', 'ultrafast',
        '-x265-params', 'log-level=error:pools=2', '-crf', '12', '-tag:v', 'hvc1',
        '-c:a', 'aac', '-b:a', '128k', '-video_track_timescale', str(rate.numerator),
        str(out / 'reference.mov'))
    manifest = {'schema': 'AVS920D001.v1', 'fps': str(rate), 'sample_rate': sample_rate,
                'source_frames': count, 'delete': [cut_start, cut_end], 'events': events,
                'output_frames': count - (cut_end - cut_start)}
    if args.mapping:
        mapping = json.loads(Path(args.mapping).read_text())
        records = sorted(mapping['records'], key=lambda r: r['timeline_start_frame'])
        cursor = 0
        clip_ranges = []
        for record in records:
            start, end = record['source_start_frame'], record['source_end_frame']
            if record['timeline_start_frame'] != cursor or record['timeline_end_frame'] - cursor != end - start:
                raise ValueError('Mapping must be continuous with no retiming')
            clip_ranges.append([start, end])
            cursor += end - start
        actual = [i for start, end in clip_ranges for i in range(start, end)]
        if actual != list(range(cut_start)) + list(range(cut_end, count)):
            raise ValueError('Mapping differs from the independent deletion oracle')
        manifest['clip_ranges'] = clip_ranges
    (out / 'manifest.json').write_text(json.dumps(manifest, indent=2) + '\n')
    wav.unlink()
    print(json.dumps({k: v for k, v in manifest.items() if k != 'events'}))


def check(args):
    manifest = json.loads(Path(args.manifest).read_text())
    rate = Fraction(manifest['fps'])
    sample_rate = manifest['sample_rate']
    a, b = manifest['delete'] if not args.uncut else (0, 0)
    expected = list(range(a)) + list(range(b, manifest['source_frames']))
    failures = []
    process = subprocess.Popen(['ffmpeg', '-v', 'error', '-i', args.media, '-map', '0:v:0',
                                '-vf', f'scale={WIDTH}:{HEIGHT}', '-fps_mode', 'passthrough',
                                '-f', 'rawvideo', '-pix_fmt', 'gray', 'pipe:1'], stdout=subprocess.PIPE)
    index = 0
    while True:
        pixels = process.stdout.read(WIDTH * HEIGHT)
        if not pixels:
            break
        if len(pixels) != WIDTH * HEIGHT:
            raise RuntimeError('truncated raw frame')
        levels = [pixels[20 * WIDTH + 22 + cell * 12] for cell in range(22)]
        threshold = (levels[0] + levels[1]) / 2
        number = sum((levels[bit + 2] > threshold) << bit for bit in range(20))
        if index >= len(expected) or number != expected[index]:
            if len(failures) < 20:
                failures.append({'frame': index, 'decoded_id': number,
                                 'expected_id': expected[index] if index < len(expected) else None})
        index += 1
    if process.wait():
        raise RuntimeError('video decode failed')
    if index != len(expected):
        failures.append({'frame_count': index, 'expected_count': len(expected)})
    probe = json.loads(subprocess.check_output(['ffprobe', '-v', 'error', '-select_streams', 'v:0',
                       '-show_frames', '-show_entries', 'frame=best_effort_timestamp_time', '-of', 'json', args.media]))
    pts_errors = [abs(float(f['best_effort_timestamp_time']) - float(Fraction(i, 1) / rate))
                  for i, f in enumerate(probe['frames'])]
    if len(pts_errors) != len(expected) or max(pts_errors, default=math.inf) > 1e-5:
        failures.append({'video_pts_max_error_s': max(pts_errors, default=None)})
    decoder = subprocess.Popen(['ffmpeg', '-v', 'error', '-i', args.media, '-map', '0:a:0',
                                '-ac', '1', '-ar', str(sample_rate), '-f', 's16le', 'pipe:1'],
                               stdout=subprocess.PIPE)
    onsets, position, next_allowed = [], 0, 0
    while chunk := decoder.stdout.read(131072):
        pcm = array.array('h', chunk)
        if sys.byteorder != 'little': pcm.byteswap()
        for i, sample in enumerate(pcm):
            absolute = position + i
            if absolute >= next_allowed and abs(sample) > 4000:
                onsets.append(absolute / sample_rate)
                next_allowed = absolute + sample_rate // 50
        position += len(pcm)
    if decoder.wait(): raise RuntimeError('audio decode failed')
    events = [e for e in manifest['events'] if e['frame'] < a or e['frame'] >= b]
    expected_times = [float(Fraction(e['frame'] - (b - a if e['frame'] >= b else 0), 1) / rate)
                      for e in events]
    offsets = [actual - target for actual, target in zip(onsets, expected_times)]
    tolerance = float(1 / rate) + 1 / sample_rate
    if len(onsets) != len(expected_times):
        failures.append({'audio_event_count': len(onsets), 'expected': len(expected_times)})
    if offsets and (max(map(abs, offsets)) > tolerance or max(offsets) - min(offsets) > float(1 / rate)):
        failures.append({'audio_max_offset_s': max(map(abs, offsets)), 'audio_offset_span_s': max(offsets) - min(offsets)})
    result = {'passed': not failures, 'frames': index, 'audio_events': len(onsets),
              'max_video_pts_error_s': max(pts_errors, default=None),
              'max_audio_offset_s': max(map(abs, offsets), default=None),
              'audio_offset_span_s': max(offsets) - min(offsets) if offsets else None,
              'event_measurements': [{'source_frame': event['frame'], 'timeline_s': target,
                                      'audio_onset_s': actual, 'offset_s': actual - target}
                                     for event, target, actual in zip(events, expected_times, onsets)],
              'failures': failures}
    print(json.dumps(result, indent=2))
    return 0 if result['passed'] else 1


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest='command', required=True)
    gen = commands.add_parser('generate')
    gen.add_argument('directory')
    gen.add_argument('--long', action='store_true')
    gen.add_argument('--mapping', help='Read-only frame sidecar for exact split boundaries')
    gen.add_argument('--frames', type=int, default=5400)
    gen.add_argument('--fps', default='60000/1001')
    gen.add_argument('--sample-rate', type=int, default=48000)
    gen.add_argument('--silent', action='store_true')
    verify = commands.add_parser('check')
    verify.add_argument('manifest')
    verify.add_argument('media')
    verify.add_argument('--uncut', action='store_true')
    args = parser.parse_args()
    sys.exit(generate(args) if args.command == 'generate' else check(args))
