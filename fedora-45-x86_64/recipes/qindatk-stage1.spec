%global __brp_check_rpaths %{nil}
%global _lto_cflags %{nil}
Name:           qindatk
Version:        0.1.0.r27
Release:        1%{?dist}
Summary:        Qt6/QML toolkit for dense desktop UIs (Stage 1 bootstrap)
License:        LGPL-3.0-or-later AND ISC AND MIT
Requires:       python3 sqlite-libs libvterm qt6-qtbase qt6-qtdeclarative qt6-qtsvg qt6-qtquick3d lcms2 alsa-lib cups-libs poppler-qt6
%description
QindaTK shared Qt6/QML toolkit (Stage 1 bootstrap).
%package -n qindatk-raster
Summary:        Native raster viewport and stylus input for QindaTK
Requires:       qindatk
%description -n qindatk-raster
Native raster viewport and document-coordinate stylus input for QindaTK.
%build
rm -rf /tmp/qtk-b && mkdir -p /tmp/qtk-b
tar -xzf /build/sources/qindatk-c0a09495d.tar.gz -C /tmp/qtk-b
cmake -B /tmp/qtk-b/b -S /tmp/qtk-b/QindaTK-c0a09495d7984218dbc08aadcab10664dda15ecb -G Ninja \
  -DCMAKE_INSTALL_PREFIX=%{_prefix} \
  -DCMAKE_INSTALL_LIBDIR=%{_libdir} \
  -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_TESTING=OFF \
  -DQINDATK_BUILD_EXAMPLES=OFF \
  -DQINDATK_BUILD_TOOLS=ON \
  -DQINDATK_QML_INSTALL_DIR=%{_libdir}/qt6/qml \
  -DQINDATK_ENABLE_DBUS=ON \
  -DQINDATK_ENABLE_ALSA=ON \
  -DQINDATK_ENABLE_FFMPEG=ON \
  -DQINDATK_ENABLE_POPPLER_QT6=ON \
  -DQINDATK_ENABLE_QUICK3D=ON \
  -DQINDATK_ENABLE_SHADER_TOOLS=ON \
  -DQINDATK_ENABLE_WIDGETS=ON \
  -DQINDATK_ENABLE_NATIVE_PRINT=ON \
  -DQINDATK_PREVIEW_QINDAQT=OFF
cmake --build /tmp/qtk-b/b
%install
DESTDIR=%{buildroot} cmake --install /tmp/qtk-b/b
mkdir -p %{buildroot}%{_libdir}/qt6/qml/QindaTK/Raster
install -m644 /tmp/qtk-b/QindaTK-c0a09495d7984218dbc08aadcab10664dda15ecb/modules/QindaTK/Raster/qmldir \
              /tmp/qtk-b/QindaTK-c0a09495d7984218dbc08aadcab10664dda15ecb/modules/QindaTK/Raster/*.qml \
              %{buildroot}%{_libdir}/qt6/qml/QindaTK/Raster/
rm -rf /tmp/qtk-b
%post -p /sbin/ldconfig
%postun -p /sbin/ldconfig
%files
/usr/bin/*
/usr/include/*
%{_libdir}/lib*
%{_libdir}/cmake/*
%{_libdir}/qt6/qml/QindaTK/*
%exclude %{_libdir}/qt6/qml/QindaTK/Raster
/usr/libexec/*
/usr/share/*
%files -n qindatk-raster
%{_libdir}/qt6/qml/QindaTK/Raster
