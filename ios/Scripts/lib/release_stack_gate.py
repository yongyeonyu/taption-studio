"""Lowers a Mach-O's LC_MAIN stack size and points an xctestrun at the given app."""
import plistlib
import struct
import sys

LC_MAIN = 0x80000028
MH_MAGIC_64 = 0xFEEDFACF


def set_stack_size(binary_path, stack_bytes):
    with open(binary_path, "rb") as file:
        binary = bytearray(file.read())
    magic, _, _, _, command_count = struct.unpack_from("<5I", binary, 0)
    if magic != MH_MAGIC_64:
        raise SystemExit(f"not a thin 64-bit Mach-O: {binary_path}")
    offset = 32
    for _ in range(command_count):
        command, size = struct.unpack_from("<2I", binary, offset)
        if command == LC_MAIN:
            struct.pack_into("<Q", binary, offset + 16, stack_bytes)
            with open(binary_path, "wb") as file:
                file.write(binary)
            return
        offset += size
    raise SystemExit(f"no LC_MAIN: {binary_path}")


def point_at_app(node, app):
    if isinstance(node, dict):
        for key, value in node.items():
            if key == "UITargetAppPath":
                node[key] = app
            elif key == "DependentProductPaths":
                node[key] = [app if path.endswith("/Taption.app") else path for path in value]
            else:
                point_at_app(value, app)
    elif isinstance(node, list):
        for item in node:
            point_at_app(item, app)


binary_path, stack_bytes, source, destination, app = sys.argv[1:6]
set_stack_size(binary_path, int(stack_bytes))
with open(source, "rb") as file:
    plist = plistlib.load(file)
point_at_app(plist, app)
with open(destination, "wb") as file:
    plistlib.dump(plist, file)
