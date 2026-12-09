Name:           noise-suppression-for-voice
Version:        1.10
Release:        1%{?dist}
Summary:        Real-time noise suppression LADSPA plugin (RNNoise) for PipeWire/QindaQt
License:        GPL-3.0-or-later
%description
Real-time noise suppression plugin based on Xiph RNNoise.
%build
rm -rf /tmp/rnnoise-build && mkdir -p /tmp/rnnoise-build
tar -xzf /build/sources/rnnoise-v1.10.tar.gz -C /tmp/rnnoise-build
cmake -B /tmp/rnnoise-build/b -S /tmp/rnnoise-build/noise-suppression-for-voice-1.10 -G Ninja \
  -DCMAKE_INSTALL_PREFIX=%{_prefix} \
  -DCMAKE_INSTALL_LIBDIR=%{_libdir} \
  -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_VST_PLUGIN=OFF \
  -DBUILD_VST3_PLUGIN=OFF \
  -DBUILD_LV2_PLUGIN=OFF \
  -DBUILD_AU_PLUGIN=OFF \
  -DBUILD_AUV3_PLUGIN=OFF \
  -DBUILD_LADSPA_PLUGIN=ON \
  -DBUILD_TESTS=OFF
cmake --build /tmp/rnnoise-build/b
%install
DESTDIR=%{buildroot} cmake --install /tmp/rnnoise-build/b
rm -rf /tmp/rnnoise-build
%files
%{_libdir}/ladspa/
