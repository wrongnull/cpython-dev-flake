{
  lib,
  makeBinaryWrapper,
  nightly,
  runCommand,
  stdenv,
  zstd,
}:

let
  target = "x86_64-unknown-linux-gnu";
  toolchain = nightly.minimal;
  # The backend links to the compiler driver from this exact nightly.
  backend = nightly.rustc-codegen-gcc.overrideAttrs (old: {
    buildInputs = (old.buildInputs or [ ]) ++ [ nightly.rustc ];
  });
  # The library name uses rustc's version, without the distribution date.
  rustcVersion = "${lib.head (lib.splitString "-nightly-" backend.version)}-nightly";
  backendFlag = "-Zcodegen-backend=${backend}/lib/rustlib/${target}/codegen-backends/librustc_codegen_gcc-${rustcVersion}.so";
  # The upstream GCC component's libgccjit also links to libzstd.
  gccComponent = nightly."gcc-${target}".overrideAttrs (old: {
    buildInputs = (old.buildInputs or [ ]) ++ [ zstd ];
  });
  libgccjit = "${gccComponent}/lib/rustlib/${target}/codegen-backends/lib/${target}/libgccjit.so";
  gccPath = lib.makeBinPath [ stdenv.cc stdenv.cc.bintools ];
in
runCommand "rustc-gcc-${toolchain.version}" {
  nativeBuildInputs = [ makeBinaryWrapper ];
} ''
  mkdir -p "$out/bin"
  makeWrapper ${toolchain}/bin/rustc "$out/bin/rustc-gcc" \
    --prefix PATH : ${gccPath} \
    --set CG_GCCJIT_LIBRARY_PATH ${libgccjit} \
    --add-flags ${lib.escapeShellArg backendFlag}
  makeWrapper ${toolchain}/bin/cargo "$out/bin/cargo-gcc" \
    --prefix PATH : ${gccPath} \
    --set CG_GCCJIT_LIBRARY_PATH ${libgccjit} \
    --set RUSTC ${toolchain}/bin/rustc \
    --set RUSTDOC ${toolchain}/bin/rustdoc \
    --set-default CARGO_BUILD_TARGET ${target} \
    --unset CARGO_ENCODED_RUSTFLAGS \
    --unset CARGO_ENCODED_RUSTDOCFLAGS \
    --suffix RUSTFLAGS ' ' ${lib.escapeShellArg backendFlag} \
    --suffix RUSTDOCFLAGS ' ' ${lib.escapeShellArg backendFlag}
''
