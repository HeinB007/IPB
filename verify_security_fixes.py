#!/usr/bin/env python3
"""
Script to verify that our security fixes are correctly implemented in IPBMaxV2.sol
"""

import os
import re

def check_file_exists(filepath):
    """Check if file exists and return its content"""
    if not os.path.exists(filepath):
        print(f"❌ File not found: {filepath}")
        return None

    with open(filepath, 'r') as f:
        return f.read()

def verify_security_fixes():
    """Verify all security fixes are properly implemented"""
    print("🔒 Verifying IPBMaxV2 Security Fixes")
    print("=" * 50)

    # Check IPBMaxV2.sol
    ipb_content = check_file_exists("contracts/IPB_Heavy/IPBMaxV2.sol")
    if not ipb_content:
        return False

    fixes_verified = []

    # 1. Check initializeV2 has onlyAdmin modifier
    print("1. Checking initializeV2 access control...")
    initializeV2_pattern = r'function initializeV2.*?external.*?reinitializer\(2\).*?onlyAdmin'
    if re.search(initializeV2_pattern, ipb_content, re.DOTALL):
        print("✅ initializeV2 has onlyAdmin modifier")
        fixes_verified.append(True)
    else:
        print("❌ initializeV2 missing onlyAdmin modifier")
        fixes_verified.append(False)

    # 2. Check sweepCredits function exists
    print("2. Checking sweepCredits function...")
    sweepCredits_pattern = r'function sweepCredits\(address from, address to, uint256 amount\) external onlyAdmin'
    if re.search(sweepCredits_pattern, ipb_content):
        print("✅ sweepCredits function exists with onlyAdmin")
        fixes_verified.append(True)
    else:
        print("❌ sweepCredits function missing or incorrect")
        fixes_verified.append(False)

    # 3. Check CreditsSweep event exists
    print("3. Checking CreditsSweep event...")
    event_pattern = r'event CreditsSweep\(address indexed from, address indexed to, uint256 amount\)'
    if re.search(event_pattern, ipb_content):
        print("✅ CreditsSweep event exists")
        fixes_verified.append(True)
    else:
        print("❌ CreditsSweep event missing")
        fixes_verified.append(False)

    # 4. Check observability functions exist
    print("4. Checking observability functions...")
    observability_functions = [
        r'function proxyAdmin\(\).*?returns \(address',
        r'function proxyImplementation\(\).*?returns \(address',
        r'function initializedVersion\(\).*?returns \(uint8'
    ]

    for i, pattern in enumerate(observability_functions):
        if re.search(pattern, ipb_content, re.DOTALL):
            print(f"✅ Observability function {i+1} exists")
            fixes_verified.append(True)
        else:
            print(f"❌ Observability function {i+1} missing")
            fixes_verified.append(False)

    # Check deployment script
    print("5. Checking deployment script timelock defaults...")
    deploy_content = check_file_exists("script/DeployIPBProxy.s.sol")
    if deploy_content:
        # Check default timelock delay is 48 hours
        if 'timelockMinDelay: vm.envOr("TIMELOCK_MIN_DELAY", uint256(48 hours))' in deploy_content:
            print("✅ Deployment script defaults to 48 hours")
            fixes_verified.append(True)
        else:
            print("❌ Deployment script timelock default incorrect")
            fixes_verified.append(False)

        # Check MINIMUM_DELAY is public
        if 'uint256 public constant MINIMUM_DELAY = 48 hours' in deploy_content:
            print("✅ MINIMUM_DELAY constant is public")
            fixes_verified.append(True)
        else:
            print("❌ MINIMUM_DELAY constant not public")
            fixes_verified.append(False)
    else:
        fixes_verified.extend([False, False])

    # Summary
    print("\n" + "=" * 50)
    total_checks = len(fixes_verified)
    passed_checks = sum(fixes_verified)

    print(f"Security Verification Results: {passed_checks}/{total_checks} checks passed")

    if passed_checks == total_checks:
        print("🎉 All security fixes verified successfully!")
        return True
    else:
        print("⚠️  Some security fixes need attention")
        return False

if __name__ == "__main__":
    success = verify_security_fixes()
    exit(0 if success else 1)