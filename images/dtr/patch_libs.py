#  Copyright (c) 2026 Contributors to the Eclipse Foundation
#
#  See the NOTICE file(s) distributed with this work for additional
#  information regarding copyright ownership.
#
#  This program and the accompanying materials are made available under the
#  terms of the Apache License, Version 2.0 which is available at
#  https://www.apache.org/licenses/LICENSE-2.0.
#
#  SPDX-License-Identifier: Apache-2.0
"""Raise libraries inside the Digital Twin Registry's Spring Boot jar to the fixed patch release of the same line.

The registry 0.12.0 ships Spring 6.2.18, Jetty 12.0.34, Micrometer 1.15.11, the PostgreSQL driver 42.7.11, Jackson
2.14/2.21 and Guava 32 with HIGH findings, all fixed in patch releases. Each replacement comes from Maven Central and is
checked against Central's SHA-1; nested jars are stored uncompressed, as Spring Boot's loader requires, and
BOOT-INF/classpath.idx and layers.idx are updated to the new file names.

    python patch_libs.py app.jar patched.jar
"""
import hashlib
import io
import re
import sys
import time
import urllib.request
import zipfile

CENTRAL = "https://repo1.maven.org/maven2"

# (group, artifact pattern, version pattern of the line, new version)
RULES = [
    ("org.springframework", r"spring-.*", r"6\.2\.\d+", "6.2.19"),
    ("org.springframework.data", r"spring-data-.*", r"3\.5\.\d+", "3.5.13"),
    ("org.eclipse.jetty", r"jetty-.*", r"12\.0\.\d+", "12.0.41"),
    ("org.eclipse.jetty.ee10", r"jetty-.*", r"12\.0\.\d+", "12.0.41"),
    ("org.eclipse.jetty.websocket", r"jetty-.*", r"12\.0\.\d+", "12.0.41"),
    ("org.eclipse.jetty.ee10.websocket", r"jetty-.*", r"12\.0\.\d+", "12.0.41"),
    ("io.micrometer", r"micrometer-.*", r"1\.15\.\d+", "1.15.12"),
    ("org.postgresql", r"postgresql", r"42\.7\.\d+", "42.7.15"),
    ("com.fasterxml.jackson.core", r"jackson-(core|databind)", r"2\.\d+\.\d+", "2.21.9"),
    ("com.fasterxml.jackson.datatype", r"jackson-datatype-.*", r"2\.21\.\d+", "2.21.9"),
    ("com.fasterxml.jackson.module", r"jackson-module-.*", r"2\.21\.\d+", "2.21.9"),
    ("com.fasterxml.jackson.dataformat", r"jackson-dataformat-.*", r"2\.21\.\d+", "2.21.9"),
    ("com.google.guava", r"guava", r"32\.\d+\.\d+-jre", "33.8.0-jre"),
]
# Jars without a matching pom.properties (Spring Framework, Micrometer, the PostgreSQL driver): group by file name.
BY_NAME = [
    ("org.springframework", re.compile(r"(spring-(?:core|jcl|beans|context|context-support|aop|aspects|expression|web|webmvc|tx|orm|jdbc|messaging))-(6\.2\.\d+)\.jar")),
    ("io.micrometer", re.compile(r"(micrometer-[a-z0-9-]+?)-(1\.15\.\d+)\.jar")),
    ("org.postgresql", re.compile(r"(postgresql)-(42\.7\.\d+)\.jar")),
]


def coordinates(name, data):
    """(group, artifact, version) of a nested jar, from its pom.properties or else from its file name."""
    with zipfile.ZipFile(io.BytesIO(data)) as nested:
        for entry in nested.namelist():
            if entry.startswith("META-INF/maven/") and entry.endswith("/pom.properties"):
                props = dict(line.split("=", 1) for line in nested.read(entry).decode().splitlines()
                             if "=" in line and not line.startswith("#"))
                if name == f"{props.get('artifactId')}-{props.get('version')}.jar":
                    return props["groupId"], props["artifactId"], props["version"]
    for group, pattern in BY_NAME:
        match = pattern.fullmatch(name)
        if match:
            return group, match.group(1), match.group(2)
    return None


def download(url, attempts=5):
    """Maven Central answers 429 or drops the connection now and then on busy shared runners: retry with a pause."""
    for attempt in range(1, attempts + 1):
        try:
            with urllib.request.urlopen(url, timeout=60) as response:
                return response.read()
        except OSError as e:  # URLError, HTTPError and timeouts are OSErrors
            if attempt == attempts:
                raise SystemExit(f"download failed after {attempts} attempts: {url}: {e}")
            print(f"download of {url} failed ({e}), retrying in {attempt * 10} s", file=sys.stderr)
            time.sleep(attempt * 10)


def fetch(group, artifact, version):
    path = f"{CENTRAL}/{group.replace('.', '/')}/{artifact}/{version}/{artifact}-{version}.jar"
    data = download(path)
    expected = download(path + ".sha1").decode().split()[0]
    if hashlib.sha1(data).hexdigest() != expected:
        raise SystemExit(f"checksum mismatch for {path}")
    return data


def main(source, target):
    renames = {}
    with zipfile.ZipFile(source) as jar, zipfile.ZipFile(target, "w") as out:
        for info in jar.infolist():
            data = jar.read(info.filename)
            name = info.filename.rsplit("/", 1)[-1]
            if info.filename.startswith("BOOT-INF/lib/") and name.endswith(".jar"):
                coords = coordinates(name, data)
                rule = coords and next((r for r in RULES if r[0] == coords[0] and re.fullmatch(r[1], coords[1])
                                        and re.fullmatch(r[2], coords[2]) and coords[2] != r[3]), None)
                if rule:
                    group, artifact, version = coords
                    data = fetch(group, artifact, rule[3])
                    new_name = f"{artifact}-{rule[3]}.jar"
                    renames[name] = new_name
                    print(f"  {group}:{artifact} {version} -> {rule[3]}")
                    info = zipfile.ZipInfo("BOOT-INF/lib/" + new_name, info.date_time)
                stored = zipfile.ZipInfo(info.filename, info.date_time)
                stored.external_attr = info.external_attr
                stored.compress_type = zipfile.ZIP_STORED
                out.writestr(stored, data)
            elif info.filename in ("BOOT-INF/classpath.idx", "BOOT-INF/layers.idx"):
                text = data.decode()
                for old, new in renames.items():
                    text = text.replace(old, new)
                out.writestr(info, text.encode())
            else:
                out.writestr(info, data)
    # the index files come after the libraries in a Boot jar; check that every rename reached them
    with zipfile.ZipFile(target) as jar:
        index = jar.read("BOOT-INF/classpath.idx").decode()
        missing = [new for new in renames.values() if new not in index]
        if missing:
            raise SystemExit(f"not in classpath.idx: {missing}")
    print(f"{len(renames)} libraries replaced")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
