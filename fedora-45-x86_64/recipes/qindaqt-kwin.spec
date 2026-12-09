%global __brp_check_rpaths %{nil}
%global _lto_cflags %{nil}
Name:           qindaqt-kwin
Version:        6.6.6.1
Release:        9%{?dist}
Summary:        QindaQt compositor: co-installable KWin 6.6 fork
License:        GPL-2.0-or-later
Requires:       hwdata polkit xorg-x11-server-Xwayland kf6-kdeclarative kf6-kirigami kf6-kitemmodels
%description
QindaQt compositor fork (KWin 6.6.6.1) co-installable alongside stock KWin.
%build
if [ ! -f /tmp/qkwin-b/b/build.ninja ]; then
  rm -rf /tmp/qkwin-b && mkdir -p /tmp/qkwin-b
  tar -xzf /build/sources/qindaqt-kwin-ac4872d87.tar.gz -C /tmp/qkwin-b
  cmake -B /tmp/qkwin-b/b -S /tmp/qkwin-b/qindaqt-kwin-ac4872d87db39c8203da4924446610d4f9009d31 -G Ninja \
    -DCMAKE_INSTALL_PREFIX=%{_prefix} \
    -DCMAKE_INSTALL_LIBDIR=%{_libdir} \
    -DCMAKE_INSTALL_LIBEXECDIR=libexec \
    -DCMAKE_BUILD_TYPE=Release \
    -DBUILD_TESTING=OFF \
    -DKWIN_BUILD_KCMS=OFF \
    -DKWIN_BUILD_RUNNERS=OFF \
    -DKWIN_BUILD_SCREENLOCKER=ON \
    -DKWIN_BUILD_GLOBALSHORTCUTS=ON \
    -DKWIN_NATIVE_SHORTCUTS=ON \
    -DKWIN_BUILD_ACTIVITIES=OFF \
    -DQINDAQT_KWIN_BUILD_TESTS=OFF \
    -DKWIN_BUILD_X11=ON
fi
cmake --build /tmp/qkwin-b/b
%install
DESTDIR=%{buildroot} cmake --install /tmp/qkwin-b/b
rm -rf /tmp/qkwin-b
%post
/sbin/ldconfig
setcap cap_sys_nice=ep /usr/bin/qindaqt-kwin 2>/dev/null || true
%postun -p /sbin/ldconfig
%files
/usr/bin/*
/usr/include/*
%{_libdir}/*
/usr/libexec/*
/usr/share/*
