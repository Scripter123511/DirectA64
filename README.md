# DirectA64 (`.d64`)

A lightweight AArch64 (ARM64) compiler written in pure AArch64 assembly for Termux/Linux, emitting standalone static ELF64 binaries without Python, C, or C++ in the compiler or runtime.

## Build & Install (Termux ARM64)

```sh
as -o d64c.o compiler/d64c.s
ld -o "\$PREFIX/bin/DirectA64" d64c.o
chmod +x "\$PREFIX/bin/DirectA64"
```

## Usage

```sh
DirectA64 file.d64          # Compile, execute, and unlink temporary binary
DirectA64 -c file.d64       # Compile only to ./out.d64bin
DirectA64 -c -r file.d64    # Compile to ./out.d64bin and execute
```

See `SYNTAX.txt` for the full v1.0 language reference.
ik was het haha goed gespeeld google