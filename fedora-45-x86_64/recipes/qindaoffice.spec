%global __brp_check_rpaths %{nil}
%global _lto_cflags %{nil}
Name:           qindaoffice
Version:        0.1.0.20261121
Release:        1%{?dist}
Summary:        QindaQt Office: Write, Calc, Show, Note, Mail, Books, Base, Diagram, Plan
License:        GPL-3.0-or-later AND Apache-2.0 AND MIT
Requires:       qindaqt-desktop qindatk qindaqt-printing pipewire libreoffice qt6-qtmultimedia
%description
QindaQt Office complete productivity suite.
%build
rm -rf /tmp/qoff-b && mkdir -p /tmp/qoff-b
tar -xzf /build/sources/qindaoffice-e9508ac30.tar.gz -C /tmp/qoff-b
tar -xzf /build/sources/qxlsx-4e82d6c07.tar.gz -C /tmp/qoff-b
rm -rf /tmp/qoff-b/QindaOffice-e9508ac308458b357e48a5ce1e5d031205654319/third_party/QXlsx
mv /tmp/qoff-b/QXlsx-4e82d6c0726dcc39020cc5491d0de77f787c18ef \
   /tmp/qoff-b/QindaOffice-e9508ac308458b357e48a5ce1e5d031205654319/third_party/QXlsx
sed -i "s|changes\.append({cache, {}, {}})|changes.append(SelectorChange{cache, {}, {}})|g" /tmp/qoff-b/QindaOffice-e9508ac308458b357e48a5ce1e5d031205654319/libs/calc_engine/src/selector_author.cpp
sed -i "s|changes\.append({changed, {}, {}})|changes.append(SelectorChange{changed, {}, {}})|g; s|out->append({changed, {}, {}})|out->append(SelectorChange{changed, {}, {}})|g" /tmp/qoff-b/QindaOffice-e9508ac308458b357e48a5ce1e5d031205654319/libs/calc_engine/src/selector_sync.cpp
cmake -B /tmp/qoff-b/b -S /tmp/qoff-b/QindaOffice-e9508ac308458b357e48a5ce1e5d031205654319 -G Ninja \
  -DCMAKE_INSTALL_PREFIX=%{_prefix} -DCMAKE_INSTALL_LIBDIR=%{_libdir} -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_TESTING=OFF -DQQO_WITH_CHARTS=ON
cmake --build /tmp/qoff-b/b
%install
DESTDIR=%{buildroot} cmake --install /tmp/qoff-b/b
install -Dm644 /tmp/qoff-b/QindaOffice-e9508ac308458b357e48a5ce1e5d031205654319/third_party/QXlsx/LICENSE \
  %{buildroot}%{_datadir}/licenses/QindaOffice/QXlsx/LICENSE
(cd %{buildroot} && find . -mindepth 1 \( -type f -o -type l \) | sed "s|^\.||; s|%|%%|g; s|^|\"|; s|$|\"|" | sort) > /tmp/qoff.files
%files -f /tmp/qoff.files
