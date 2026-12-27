#!/bin/sh
# Reproduce the file:vendor/htmlflow input in clean Docker and CI checkouts.
# The reviewed fork of @specious/htmlflow 1.1.0 changes only its parser dependency.
set -eu
mkdir -p vendor
mkdir vendor/htmlflow
cd vendor/htmlflow
wget -q -O htmlflow.tgz 'https://registry.npmjs.org/@specious/htmlflow/-/htmlflow-1.1.0.tgz'
echo '42fec8a7516ae580f8856fc507d1ab1f0a7f822a9cbb78ee4540aae25fb79c72  htmlflow.tgz' | sha256sum -c -
tar -xzf htmlflow.tgz --strip-components=1
rm htmlflow.tgz
sed -i 's/"htmlparser2": "\^8\.0\.1"/"htmlparser2": "12.0.0"/' package.json
echo '28801ec5f81bba4dfdcf85e9db90b271750a0370d8c515f49b4c8637072e1064  package.json' | sha256sum -c -
