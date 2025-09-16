#!/usr/bin/env python3

import re
import sys

def fix_pranks(filename):
    with open(filename, 'r') as f:
        content = f.read()

    lines = content.split('\n')
    result = []
    i = 0

    while i < len(lines):
        line = lines[i]
        result.append(line)

        # Check if this line contains vm.startPrank(tx.origin, tx.origin);
        if 'vm.startPrank(tx.origin, tx.origin);' in line:
            # Look ahead to find the next meaningful operation
            j = i + 1
            found_operation = False

            while j < len(lines):
                next_line = lines[j].strip()
                if (next_line.startswith('ipb.exec') or
                    next_line.startswith('vm.expectRevert();') or
                    next_line.startswith('ipb.approve') or
                    next_line.startswith('ipb.setApprovalForAll')):

                    found_operation = True
                    # Add the lines between start and operation
                    for k in range(i + 1, j + 1):
                        result.append(lines[k])
                    # Add stopPrank after the operation
                    result.append(lines[i][:lines[i].index('vm.startPrank')] + 'vm.stopPrank();')
                    i = j
                    break
                elif next_line and not next_line.startswith('//') and not next_line.startswith('vm.deal'):
                    # Found some other operation, stop here
                    break
                j += 1

            if not found_operation:
                # Just add stopPrank after startPrank if no specific operation found
                i += 1
                while i < len(lines) and (not lines[i].strip() or lines[i].strip().startswith('//') or 'vm.deal' in lines[i]):
                    result.append(lines[i])
                    i += 1
                if i < len(lines):
                    result.append(lines[i])
                    # Find appropriate indentation
                    indent = ''
                    for char in line:
                        if char in [' ', '\t']:
                            indent += char
                        else:
                            break
                    result.append(indent + 'vm.stopPrank();')
                continue

        i += 1

    return '\n'.join(result)

if __name__ == '__main__':
    filename = sys.argv[1]
    fixed_content = fix_pranks(filename)
    with open(filename, 'w') as f:
        f.write(fixed_content)
    print(f"Fixed pranks in {filename}")