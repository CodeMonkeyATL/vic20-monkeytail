# the target machines the build tools know, dot-sourced by the other scripts. One switch picks
# everything that differs between machines; add a machine here and the rest of the tools follow.
#   Emulator     VICE's program for it
#   Port         the emulator's remote monitor port, different per machine so both can run at once
#   LoadAddress  where BASIC programs start (petcat -l, in hex)
#   MaxListed    longest line the screen editor can edit, as listed (4 rows of 22 on a VIC, 2 of 40 on a C64
#                or a Plus/4)
#   Basic        the BASIC dialect, for petcat (-w2 or -w3) and the tokenizer (basic-tokens.ps1): '2' for
#                BASIC V2, '3.5' for the Plus/4's BASIC 3.5
#   Spaces       $true when the lint allows spaces outside strings: on the Plus/4 (about 60K free) code stays
#                readable until a tightening pass needs the bytes (the user, 2026-11-27)
#   Shared       folder next to the repos (opt-in) that collects each build and is the emulator's drive 8
#   Args         emulator options for a fresh start
#   Resources    (VIC-20 only) monitor resourceset commands sent before each autostart into a running
#                emulator, so its RAM expansion matches the program even when xvic was started for another
# drive 8 as a folder on the PC (the virtual filesystem): no true drive emulation, and the kernal traps on.
# Given on every start, so the tools don't depend on settings VICE saved from an earlier session.
$DriveArgs = @('+drive8truedrive', '-trapdevice8')

function Get-Machine([string]$name) {
    switch ($name) {
        'c64' {
            return @{ Name = 'c64'; Emulator = 'x64sc'; Port = 6511; LoadAddress = '0801'; MaxListed = 80
                      Basic = '2'; Spaces = $false; Shared = 'sd-c64'; Args = @('-keymap', '0') + $DriveArgs }
        }
        'plus4' {
            return @{ Name = 'plus4'; Emulator = 'xplus4'; Port = 6512; LoadAddress = '1001'; MaxListed = 80
                      Basic = '3.5'; Spaces = $true; Shared = 'sd-plus4'; Args = @('-keymap', '0') + $DriveArgs }
        }
        { $_ -in 'vic20-8k', 'vic20-16k' } {
            # RAM in block 1 (8K) or blocks 1-2 (16K) moves BASIC to $1201 and screen RAM to 4096
            $blocks = if ($name -eq 'vic20-8k') { '1' } else { '1,2' }
            return @{ Name = $name; Emulator = 'xvic'; Port = 6510; LoadAddress = '1201'; MaxListed = 88
                      Basic = '2'; Spaces = $false; Shared = 'prgs-latest'
                      Args = @('-memory', $blocks, '-keymap', '0') + $DriveArgs; Resources = Get-VicRam $blocks }
        }
        default {
            return @{ Name = 'vic20'; Emulator = 'xvic'; Port = 6510; LoadAddress = '1001'; MaxListed = 88
                      Basic = '2'; Spaces = $false; Shared = 'prgs-latest'
                      Args = @('-memory', 'none', '-keymap', '0') + $DriveArgs; Resources = Get-VicRam '' }
        }
    }
}

# xvic's RAM expansion as resourceset commands: blocks 0 (3K at $0400), 1, 2, 3 and 5 (8K each);
# $blocks lists the ones to turn on, e.g. '1,2'
function Get-VicRam([string]$blocks) {
    $on = $blocks -split ',' | Where-Object { $_ }
    return @('0', '1', '2', '3', '5') | ForEach-Object {
        'resourceset "RAMBlock{0}" "{1}"' -f $_, [int]($on -contains $_)
    }
}

# a source file's machine comes from its name, the same suffixes as the CI workflow: name-c64.bas is
# a C64 program, name-plus4.bas a Plus/4 one, name-vic20-8k.bas and name-vic20-16k.bas a VIC-20 with
# that much RAM added, anything else an unexpanded VIC-20
function Get-MachineForFile([string]$basFile) {
    $name = [System.IO.Path]::GetFileNameWithoutExtension($basFile)
    if ($name -match '-c64$') {
        return Get-Machine 'c64'
    }
    if ($name -match '-plus4$') {
        return Get-Machine 'plus4'
    }
    if ($name -match '-vic20-(8k|16k)$') {
        return Get-Machine ('vic20-' + $Matches[1])
    }
    return Get-Machine 'vic20'
}

# a net-mock folder next to the repos (opt-in) becomes drive 9 on every emulator the tools start,
# so a VIC-20 and a C64 running side by side share it: the mock network between them
function Get-NetMockArgs([string]$reposDir) {
    $netMock = Join-Path $reposDir 'net-mock'
    if (Test-Path -PathType Container $netMock) {
        return @('+drive9truedrive', '-trapdevice9', '-fs9', $netMock)
    }
    return @()
}
