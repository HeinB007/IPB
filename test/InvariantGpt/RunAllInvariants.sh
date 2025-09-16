#!/bin/bash

# RunAllInvariants.sh - Comprehensive test runner for IPB invariant tests
#
# This script runs all invariant tests in the InvariantGpt directory with
# proper reporting, error handling, and categorization.

set -e  # Exit on any error

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
PURPLE='\033[0;35m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# Configuration
FORGE_PATH="/Users/heinbezuidenhout/.foundry/bin/forge"
TEST_DIR="test/InvariantGpt"
VERBOSITY="-vv"
GAS_REPORT=""
PROFILE=""

# Usage function
usage() {
    echo "Usage: $0 [OPTIONS] [CATEGORY]"
    echo ""
    echo "OPTIONS:"
    echo "  -v, --verbose     Extra verbose output (-vvv)"
    echo "  -vv, --very-verbose  Maximum verbosity (-vvvv)"
    echo "  -g, --gas         Include gas reporting"
    echo "  -p, --profile     Use invariant profile"
    echo "  -h, --help        Show this help message"
    echo ""
    echo "CATEGORIES:"
    echo "  geometry          Run geometry invariant tests (G1-G4)"
    echo "  state             Run state machine invariant tests (S1-S4)"
    echo "  marketplace       Run marketplace invariant tests (M1-M3)"
    echo "  accounting        Run accounting invariant tests (A1-A3)"
    echo "  erc721            Run ERC721 supply invariant tests (N1-N3)"
    echo "  locking           Run locking invariant tests (L1)"
    echo "  pause             Run pause invariant tests (P1)"
    echo "  events            Run event-coupled geometry tests (E1-E2)"
    echo "  all               Run all invariant tests (default)"
    echo ""
    echo "Examples:"
    echo "  $0                    # Run all tests with default settings"
    echo "  $0 geometry           # Run only geometry tests"
    echo "  $0 -g -v accounting   # Run accounting tests with gas reports and verbose output"
    echo "  $0 --profile all      # Run all tests with invariant profile"
}

# Parse command line arguments
CATEGORY="all"
while [[ $# -gt 0 ]]; do
    case $1 in
        -v|--verbose)
            VERBOSITY="-vvv"
            shift
            ;;
        -vv|--very-verbose)
            VERBOSITY="-vvvv"
            shift
            ;;
        -g|--gas)
            GAS_REPORT="--gas-report"
            shift
            ;;
        -p|--profile)
            PROFILE="--profile invariant"
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        geometry|state|marketplace|accounting|erc721|locking|pause|events|all)
            CATEGORY="$1"
            shift
            ;;
        *)
            echo "Unknown option: $1"
            usage
            exit 1
            ;;
    esac
done

# Function to print section headers
print_header() {
    echo ""
    echo -e "${BLUE}============================================================${NC}"
    echo -e "${BLUE}  $1${NC}"
    echo -e "${BLUE}============================================================${NC}"
    echo ""
}

# Function to print test category headers
print_category() {
    echo ""
    echo -e "${CYAN}------------------------------------------------------------${NC}"
    echo -e "${CYAN}  $1${NC}"
    echo -e "${CYAN}------------------------------------------------------------${NC}"
}

# Function to run tests for a specific pattern
run_test_pattern() {
    local pattern="$1"
    local description="$2"
    local cmd="$FORGE_PATH test --match-path \"$pattern\" $VERBOSITY $GAS_REPORT $PROFILE"

    print_category "$description"
    echo -e "${YELLOW}Running: $cmd${NC}"
    echo ""

    if eval $cmd; then
        echo -e "${GREEN}✓ $description tests PASSED${NC}"
        return 0
    else
        echo -e "${RED}✗ $description tests FAILED${NC}"
        return 1
    fi
}

# Function to run individual test files
run_individual_tests() {
    local category="$1"
    local pattern="$2"
    local files=($(find "$TEST_DIR" -path "$pattern" -name "*.t.sol" | sort))

    if [ ${#files[@]} -eq 0 ]; then
        echo -e "${YELLOW}No test files found for pattern: $pattern${NC}"
        return 0
    fi

    local passed=0
    local failed=0
    local total=${#files[@]}

    for file in "${files[@]}"; do
        local basename=$(basename "$file" .t.sol)
        local cmd="$FORGE_PATH test --match-contract \"$basename\" $VERBOSITY $GAS_REPORT $PROFILE"

        echo -e "${PURPLE}Running: $basename${NC}"

        if eval $cmd > /dev/null 2>&1; then
            echo -e "${GREEN}  ✓ $basename PASSED${NC}"
            ((passed++))
        else
            echo -e "${RED}  ✗ $basename FAILED${NC}"
            ((failed++))

            # Show error details for failed tests
            echo -e "${YELLOW}    Error details:${NC}"
            eval $cmd 2>&1 | tail -n 10 | sed 's/^/    /'
        fi
    done

    echo ""
    echo -e "${CYAN}$category Summary: $passed/$total tests passed${NC}"

    if [ $failed -gt 0 ]; then
        return 1
    fi
    return 0
}

# Main execution
main() {
    print_header "IPB Invariant Test Suite"

    echo -e "${YELLOW}Configuration:${NC}"
    echo "  Forge path: $FORGE_PATH"
    echo "  Test directory: $TEST_DIR"
    echo "  Verbosity: $VERBOSITY"
    echo "  Gas reporting: ${GAS_REPORT:-disabled}"
    echo "  Profile: ${PROFILE:-default}"
    echo "  Category: $CATEGORY"

    # Check if forge exists
    if [ ! -f "$FORGE_PATH" ]; then
        echo -e "${RED}Error: Forge not found at $FORGE_PATH${NC}"
        exit 1
    fi

    # Check if test directory exists
    if [ ! -d "$TEST_DIR" ]; then
        echo -e "${RED}Error: Test directory not found: $TEST_DIR${NC}"
        exit 1
    fi

    local overall_success=0

    case $CATEGORY in
        geometry)
            run_test_pattern "$TEST_DIR/geometry/*.t.sol" "Geometry Invariants (G1-G4)" || overall_success=1
            ;;
        state)
            run_test_pattern "$TEST_DIR/state/*.t.sol" "State Machine Invariants (S1-S4)" || overall_success=1
            ;;
        marketplace)
            run_test_pattern "$TEST_DIR/marketplace/*.t.sol" "Marketplace Invariants (M1-M3)" || overall_success=1
            ;;
        accounting)
            run_test_pattern "$TEST_DIR/accounting/*.t.sol" "Accounting Invariants (A1-A3)" || overall_success=1
            ;;
        erc721)
            run_test_pattern "$TEST_DIR/erc721/*.t.sol" "ERC721 Supply Invariants (N1-N3)" || overall_success=1
            ;;
        locking)
            run_test_pattern "$TEST_DIR/locking/*.t.sol" "Locking Invariants (L1)" || overall_success=1
            ;;
        pause)
            run_test_pattern "$TEST_DIR/pause/*.t.sol" "Pause Invariants (P1)" || overall_success=1
            ;;
        events)
            run_test_pattern "$TEST_DIR/events/*.t.sol" "Event-Coupled Geometry Tests (E1-E2)" || overall_success=1
            ;;
        all)
            print_header "Running All Invariant Tests"

            # Run each category
            run_individual_tests "Geometry" "$TEST_DIR/geometry/*.t.sol" || overall_success=1
            run_individual_tests "State Machine" "$TEST_DIR/state/*.t.sol" || overall_success=1
            run_individual_tests "Marketplace" "$TEST_DIR/marketplace/*.t.sol" || overall_success=1
            run_individual_tests "Accounting" "$TEST_DIR/accounting/*.t.sol" || overall_success=1
            run_individual_tests "ERC721 Supply" "$TEST_DIR/erc721/*.t.sol" || overall_success=1
            run_individual_tests "Locking" "$TEST_DIR/locking/*.t.sol" || overall_success=1
            run_individual_tests "Pause" "$TEST_DIR/pause/*.t.sol" || overall_success=1
            run_individual_tests "Events" "$TEST_DIR/events/*.t.sol" || overall_success=1

            # Final comprehensive run
            print_header "Final Comprehensive Test Run"
            run_test_pattern "$TEST_DIR/**/*.t.sol" "All Invariant Tests" || overall_success=1
            ;;
        *)
            echo -e "${RED}Error: Unknown category: $CATEGORY${NC}"
            usage
            exit 1
            ;;
    esac

    # Final summary
    print_header "Test Results Summary"

    if [ $overall_success -eq 0 ]; then
        echo -e "${GREEN}🎉 ALL TESTS PASSED! 🎉${NC}"
        echo ""
        echo -e "${GREEN}The IPB contract maintains all tested invariants.${NC}"
        echo -e "${GREEN}The contract appears to be functioning correctly.${NC}"
    else
        echo -e "${RED}❌ SOME TESTS FAILED ❌${NC}"
        echo ""
        echo -e "${RED}One or more invariants are violated.${NC}"
        echo -e "${RED}Please review the test output above for details.${NC}"
        echo ""
        echo -e "${YELLOW}Possible actions:${NC}"
        echo "  1. Review failing test output for specific violation details"
        echo "  2. Check if violations are expected behavior or actual bugs"
        echo "  3. Fix contract logic if violations indicate real issues"
        echo "  4. Update test expectations if violations are intended behavior"
    fi

    # Test statistics
    echo ""
    echo -e "${CYAN}Test Categories Covered:${NC}"
    echo "  • Geometry Invariants (G1-G4): Area conservation, overlaps, uniqueness"
    echo "  • State Machine Invariants (S1-S4): State transitions and consistency"
    echo "  • Marketplace Invariants (M1-M3): Offer/proposal rules and restrictions"
    echo "  • Accounting Invariants (A1-A3): Escrow accounting and solvency"
    echo "  • ERC721 Supply Invariants (N1-N3): Token supply and transfer controls"
    echo "  • Locking Invariants (L1): Concurrency control"
    echo "  • Pause Invariants (P1): Emergency pause functionality"
    echo "  • Event Invariants (E1-E2): Event data correctness"

    exit $overall_success
}

# Run main function
main "$@"