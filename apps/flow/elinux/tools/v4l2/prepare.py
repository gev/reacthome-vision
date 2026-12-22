"""Add the Pi decoder to a fresh copy of the pinned SDK wrapper."""
from pathlib import Path
import shutil
import sys

here = Path(__file__).resolve().parent
wrapper = Path(sys.argv[1])


def replace_once(path, before, after):
    text = path.read_text()
    if text.count(before) != 1:
        raise SystemExit(f'Unexpected wrapper revision: {path} does not match')
    path.write_text(text.replace(before, after))


for name in ['vision_decoder_factory.cc', 'vision_decoder_factory.h', 'vision_v4l2.h']:
    shutil.copyfile(here / name, wrapper / 'src' / name)

build = wrapper / 'BUILD.gn'
replace_once(build, '    "src/rtc_peerconnection_factory_impl.cc",', '''    "src/rtc_peerconnection_factory_impl.cc",
    "src/vision_decoder_factory.cc",
    "src/vision_decoder_factory.h",
    "src/vision_v4l2.h",''')
replace_once(build, '    "../api/video_codecs:builtin_video_decoder_factory",',
             '''    "../api/video_codecs:builtin_video_decoder_factory",
    "../api/video_codecs:video_codecs_api",
    "../modules/video_coding:video_codec_interface",''')
factory = wrapper / 'src' / 'rtc_peerconnection_factory_impl.cc'
replace_once(factory, '#include "rtc_peerconnection_factory_impl.h"',
             '''#include "rtc_peerconnection_factory_impl.h"
#include "vision_decoder_factory.h"''')
replace_once(factory, '''        webrtc::CreateBuiltinVideoEncoderFactory(),
        webrtc::CreateBuiltinVideoDecoderFactory(),''',
             '''        webrtc::CreateBuiltinVideoEncoderFactory(),
        webrtc::CreateVisionDecoderFactory(),''')
