{
  description = "cpython-dev-flake: Linux development shells for CPython and Rust-for-CPython";

  inputs.nixpkgs.url = "tarball+https://channels.nixos.org/nixpkgs-unstable/nixexprs.tar.zst";
  inputs.rust-overlay = {
    url = "github:oxalica/rust-overlay/cbb147b0c1ba528cf4cf888be59d4b236ed0c59f";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = { self, nixpkgs, rust-overlay, ... }: {
    packages.x86_64-linux.rustc-gcc =
      let
        pkgs = nixpkgs.legacyPackages.x86_64-linux;
        nightly = (rust-overlay.lib.mkRustBin { } pkgs).nightly."2026-12-20";
      in pkgs.callPackage ./nix/rustc-gcc.nix { inherit nightly; };

    checks.x86_64-linux.rustc-gcc =
      let
        pkgs = nixpkgs.legacyPackages.x86_64-linux;
      in pkgs.runCommand "rustc-gcc-smoke" {
        nativeBuildInputs = [ pkgs.binutils self.packages.x86_64-linux.rustc-gcc ];
      } ''
        mkdir -p src
        printf '%s\n' '[package]' 'name = "gcc-smoke"' 'version = "0.1.0"' 'edition = "2024"' > Cargo.toml
        printf '%s\n' 'fn main() { println!("hello GCC"); }' > src/main.rs
        cat > src/lib.rs <<'EOF'
        /// ```
        /// assert_eq!(gcc_smoke::answer(), 42);
        /// ```
        pub fn answer() -> u32 { 42 }
        EOF
        export CARGO_HOME="$TMPDIR/cargo"
        rustc-gcc --edition=2024 src/main.rs -o rustc-smoke
        cargo-gcc build --offline
        cargo-gcc test --offline
        for exe in ./rustc-smoke ./target/x86_64-unknown-linux-gnu/debug/gcc-smoke; do
          test "$("$exe")" = 'hello GCC'
          readelf -p .comment "$exe" | grep -F 'with libgccjit'
        done
        touch "$out"
      '';

    devShells = nixpkgs.lib.genAttrs [ "x86_64-linux" "aarch64-linux" ] (system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
        mkCPythonShell = extraTools: pkgs.mkShell {
          nativeBuildInputs = (with pkgs; [
            gnumake
            pkg-config
            python314
            git
            gdb
            strace
            lcov
            cmake
            curl
            uv
            xvfb-run
          ]) ++ extraTools;

          buildInputs = with pkgs; [
            bzip2
            expat  # Optional: --with-system-expat
            gdbm   # Includes the ndbm compatibility library
            libffi
            libuuid
            libx11
            mpdecimal
            ncurses
            openssl
            readline
            sqlite
            tcl-8_6
            tk-8_6
            xz
            zlib
            zstd
          ];

          shellHook = ''
            # Do not let the bootstrap Python's Nix setup hook select its
            # site-packages and sysconfig data for the newly built ./python.
            unset PYTHONPATH _PYTHON_HOST_PLATFORM _PYTHON_SYSCONFIGDATA_NAME
            unset PYTHONHASHSEED PYTHONNOUSERSITE
          '';
        };
      in {
        default = mkCPythonShell [ pkgs.llvmPackages_21.lldb ];
        jit = mkCPythonShell (with pkgs.llvmPackages_21; [ clang llvm lldb ]);
        rust = mkCPythonShell (with pkgs; [ rustc cargo rustfmt clippy rustPlatform.bindgenHook ]);
      } // nixpkgs.lib.optionalAttrs (system == "x86_64-linux") {
        rustc-gcc = mkCPythonShell [ pkgs.rustPlatform.bindgenHook self.packages.${system}.rustc-gcc ];
      });
  };
}
