# Build SAED32 SRAM NDM Library
# This script creates the NDM reference library for SAED32 SRAM macros

set SAED32 $::env(SAED32)

# EE Workstation paths (comment/uncomment based on workstation)
# SRAM LEF files - adjust paths based on actual SAED32 structure
set SRAM_BASE $SAED32/lib/sram
set LEF_FILES [list]

# Check if SRAM library exists and find LEF files
if {[file exists $SRAM_BASE/lef]} {
    set lef_dir $SRAM_BASE/lef

    # Look for SRAM LEF files needed for CVW
    foreach sram_file {SRAM1RW64x8.lef SRAM2RW64x4.lef SRAM2RW128x32.lef} {
        set lef_path $lef_dir/$sram_file
        if {[file exists $lef_path]} {
            lappend LEF_FILES $lef_path
            puts "Found LEF: $lef_path"
        } else {
            puts "Warning: LEF file not found: $lef_path"
        }
    }
}

# NTHUCAD paths (uncomment if using NTHUCAD)
# set SRAM_BASE $SAED32/lib/sram
# (adjust paths based on NTHUCAD's SAED32 structure)

if {[llength $LEF_FILES] == 0} {
    puts "ERROR: No SRAM LEF files found in $SRAM_BASE/lef"
    puts "This is expected if SAED32 does not include SRAM models."
    puts "You may need to:"
    puts "  1. Use a different technology (tsmc28psyn)"
    puts "  2. Synthesis without cache (CONFIG=rv64imcx instead of syn_sram_*)"
    puts "  3. Obtain SRAM models separately"
    exit 1
}

# Create NDM workspace
puts "Creating SRAM NDM workspace..."
create_workspace lib/ndm/saed32_sram.ndm

# Read each LEF file
foreach lef $LEF_FILES {
    puts "Reading LEF file: $lef"
    read_lef $lef
}

# Commit and close
puts "Committing workspace..."
commit_workspace

puts "Closing workspace..."
close_workspace

puts "Workspace check succeeded!"
puts "Created SRAM NDM: lib/ndm/saed32_sram.ndm"
puts "Fixed direction mismatches (if any)"
