# Build SAED32 Standard Cell NDM Library
# This script creates the NDM reference library for SAED32 standard cells
# For EE Workstation only (NTHUCAD users should use pre-built NDM)

set SAED32 $::env(SAED32)

# EE Workstation paths (comment/uncomment based on workstation)
set LEF_FILE $SAED32/lib/stdcell_rvt/lef/saed32nm_rvt_1p9m.lef
set DB_FILE  $SAED32/lib/stdcell_rvt/db_nldm/saed32rvt_tt1p05v25c.db

# NTHUCAD paths (uncomment if using NTHUCAD - should use pre-built NDM)
# set LEF_FILE $SAED32/lib/stdcell_rvt/lef/saed32nm_rvt_1p9m.lef
# set DB_FILE  $SAED32/lib/stdcell_rvt/db_nldm/saed32rvt_tt1p05v25c.db

# Check if files exist
if {![file exists $LEF_FILE]} {
    puts "ERROR: LEF file not found: $LEF_FILE"
    exit 1
}

if {![file exists $DB_FILE]} {
    puts "ERROR: DB file not found: $DB_FILE"
    exit 1
}

# Create NDM workspace
puts "Creating standard-cell NDM workspace..."
create_workspace lib/ndm/saed32_stdcell.ndm -technology $LEF_FILE

# Read timing library
puts "Reading timing library..."
read_db $DB_FILE

# Commit and close
puts "Committing workspace..."
commit_workspace

puts "Closing workspace..."
close_workspace

puts "Workspace check succeeded!"
puts "Created standard-cell NDM: lib/ndm/saed32_stdcell.ndm"
