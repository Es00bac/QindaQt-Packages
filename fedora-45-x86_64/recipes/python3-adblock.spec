%global _enable_debug_package 0
%global debug_package %{nil}
%global __brp_check_rpaths %{nil}
Name:           python3-adblock
Version:        0.6.0
Release:        1%{?dist}
Summary:        Brave adblock-rust Python bindings (required by QindaWeb blocker worker)
License:        MIT OR Apache-2.0
Requires:       python3
%description
Python wrapper for Brave adblock-rust engine used by QindaWeb.
%install
PYLIB=$(python3 -c "import sysconfig; print(sysconfig.get_path(\"platlib\"))")
mkdir -p "%{buildroot}${PYLIB}"
python3 -m zipfile -e /build/sources/adblock-0.6.0-abi3.whl "%{buildroot}${PYLIB}"
%files
%{python3_sitearch}/adblock*
