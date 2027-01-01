.intel_syntax noprefix
.text
# Minigolf Maniacs 1.0 uses a fixed image base of 0x400000.
# Each .org specifies a file offset. The end of each block limits its
# size and fills the space left by removed instructions with NOPs.
.equ screenW, 0x4f2190
.equ screenH, 0x4f2194
.equ logicalW, 0x4f2198
.equ logicalH, 0x4f219c
.equ margin, 0x525a1c
.equ menuActive, 0x525a24
.equ clientW, 0x523f04
.equ clientH, 0x523f08
.equ metrics, 0x4ea3f4

# glViewport(margin, 0, width - 2*margin, height).
.org 0x109c
    add esp, 0x1c
    mov eax, [margin]
    mov ecx, [clientW]
    sub ecx, eax
    sub ecx, eax
    push dword ptr [clientH]
    push ecx
    push 0
    push eax
    jmp viewport
.org 0x10df, 0x90
viewport:

# setViewport(-1,-1) initializes the HUD. The first call precedes window creation.
# Scale the 640x480 menus to the available height and center them horizontally.
.org 0x1890
set_viewport:
    mov edx, [esp+4]
    mov ecx, [esp+8]
    mov dword ptr [margin], 0
    mov byte ptr [menuActive], 0
    test edx, edx
    js set_hud
    mov byte ptr [menuActive], 1
    mov eax, [clientW]
    mov [screenW], eax
    mov eax, [clientH]
    mov [screenH], eax
    mov [logicalW], edx
    mov [logicalH], ecx
    shl eax, 2
    xor edx, edx
    mov ecx, 3
    div ecx
    mov ecx, [screenW]
    sub ecx, eax
    jge center
    xor ecx, ecx
center:
    shr ecx, 1
    mov [margin], ecx
    ret
.org 0x18f9, 0x90

# Map clicks and mouse movement to logical game coordinates.
# The engine uses screenH - y for the OpenGL y coordinate.
.org 0x1900
    push esi
    mov esi, [clientW]
    mov edx, [margin]
    sub esi, edx
    sub esi, edx
    mov ecx, [esp+8]
    mov eax, [ecx]
    sub eax, edx
    imul eax, dword ptr [logicalW]
    cdq
    idiv esi
    mov [ecx], eax
    mov ecx, [esp+12]
    mov eax, [ecx]
    imul eax, dword ptr [logicalH]
    cdq
    idiv dword ptr [clientH]
    sub eax, [logicalH]
    add eax, [screenH]
    mov [ecx], eax
    pop esi
    ret
.org 0x1972, 0x90

# The new archive name does not fit in the original scripts.rbx slot.
.equ archive_offset, 0xe9df0
.org 0x23c0
    .long 0x400000 + archive_offset

# Read SM_CXSCREEN and SM_CYSCREEN instead of assuming a 4:3 desktop.
.org 0x2662
    call read_display
    push dword ptr [0x524618]
.org 0x2688, 0x90

# Return the setViewport result to the preferences script.
.org 0xb518
    call viewport_command
    add esp, 12
    jmp shell_result
.org 0xb522, 0x90
.org 0xb585
shell_result:

.org 0x2cee0
read_int:
.org 0x2cf30
write_int:

# Set up the perspective projection before calculating the clipping planes.
# Keep y = near * tan(fovY / 2). During play, x = y * width / height.
# Preserve the original field of view for 3D menu previews.
.org 0x57460
    fld dword ptr [esi+0x8c]
    fmul dword ptr [0x4eb73c]
    fptan
    fstp st(0)
    fmul dword ptr [esi+0x10]
    fst dword ptr [esi+8]
    fld st(0)
    cmp byte ptr [menuActive], 0
    jne preview
    fimul dword ptr [clientW]
    fidiv dword ptr [clientH]
store_x:
    fst dword ptr [esi+4]
    fchs
    fstp dword ptr [esi]
    fchs
    fstp dword ptr [esi+12]
.org 0x574a4, 0x90

# Both modes keep the current desktop display settings.
.org 0xd8211
    mov byte ptr [0x54efba], 0
    call is_windowed
    je framed
    jmp popup

preview:
    fstp st(0)
    fld dword ptr [esi+0x88]
    fmul dword ptr [0x4eb73c]
    fptan
    fstp st(0)
    fmul dword ptr [esi+0x10]
    jmp store_x
popup:
    mov eax, [esp+8]
    push 0
    push dword ptr [0x54f300]
    push 0
    push 0
    push dword ptr [screenH]
    push dword ptr [screenW]
    mov ecx, [0x54efe4]
    sub ecx, [screenH]
    sar ecx, 1
    push ecx
    mov ecx, [0x54efe0]
    sub ecx, [screenW]
    sar ecx, 1
    push ecx
    push 0x84000000
    push eax
    push dword ptr [0x54efc0]
    push 0x40000
    call dword ptr [0x4ea3f8]
    mov [0x54efb4], eax
    jmp show
.org 0xd82b8, 0x90
framed:
    # Reuse the game's original framed window and title bar.
.org 0xd82f5
    jmp center_frame
.org 0xd8316, 0x90
frame_created:
.org 0xd831d
show:

# Skip restoring display settings and shortcuts we never changed.
.org 0xd96d1
    jmp cleanup
.org 0xd96ec, 0x90
cleanup:

# Center the crosshair and invert Y in HUD coordinates.
.org 0xd9800
    mov eax, [screenH]
    ret
    mov eax, [screenW]
.org 0xd980b, 0x90

.org 0xd98fc
    call to_screen
.org 0xd9904, 0x90

# Free space at the end of .text. Addresses are absolute in this fixed image.
.org 0xe97c0
# Keep the existing display keys so earlier saves retain their settings.
.asciz "WideWindow"
.org 0xe97d0
.asciz "WideWidth"
.org 0xe97e0
.asciz "WideHeight"
.org 0xe97f0
.asciz "WideDesktopW"
.org 0xe9800
.asciz "WideDesktopH"

.macro pref_read key
    push 0
    push \key
    push 0x4f2388
    mov ecx, 0x529e50
    call read_int
.endm
.macro pref_write key, value
    push \value
    push \key
    push 0x4f2388
    mov ecx, 0x529e50
    call write_int
.endm
is_windowed:
    pref_read 0x4e97c0
    cmp eax, 1
    ret

read_display:
    push esi
    push edi
    push ebx
    push 0
    call dword ptr [metrics]
    mov esi, eax
    push 1
    call dword ptr [metrics]
    mov edi, eax
    # Report the desktop dimensions to the menu even in a smaller window.
    pref_write 0x4e97f0, esi
    pref_write 0x4e9800, edi
    pref_read 0x4e97d0
    mov ebx, eax
    pref_read 0x4e97e0
    push ebp
    mov ebp, eax
    call is_windowed
    jne check_size
    sub esi, 32
    sub edi, 96
check_size:
    cmp ebx, 640
    jl automatic
    cmp ebp, 480
    jl automatic
    cmp ebx, esi
    jg automatic
    cmp ebp, edi
    jg automatic
    lea ecx, [ebx+2*ebx]
    lea edx, [4*ebp]
    cmp ecx, edx
    jl automatic
    mov esi, ebx
    mov edi, ebp
    jmp size_ready
automatic:
.ifdef fixedWidth
    mov esi, fixedWidth
    mov edi, fixedHeight
.else
    call is_windowed
    jne size_ready
    # Auto sizes the window to 7/8 of the screen and preserves the aspect ratio.
    add esi, 32
    add edi, 96
    mov ecx, esi
    mov edx, edi
    shr ecx, 3
    shr edx, 3
    sub esi, ecx
    sub edi, edx
.endif
size_ready:
    mov [screenW], esi
    mov edx, edi
    pop ebp
    pop ebx
    pop edi
    pop esi
    ret

# Apply the inverse transform to SetCursorPos in menus and during play.
to_screen:
    mov eax, [esp+16]
    mov edx, [margin]
    mov ecx, [clientW]
    sub ecx, edx
    sub ecx, edx
    imul eax, ecx
    # Round up when moving the crosshair. Reads round down, so a round trip
    # preserves the original X coordinate.
    add eax, [logicalW]
    dec eax
    cdq
    idiv dword ptr [logicalW]
    add eax, [margin]
    push eax
    mov eax, [esp+24]
    sub eax, [screenH]
    imul eax, dword ptr [clientH]
    cdq
    idiv dword ptr [logicalH]
    add eax, [clientH]
    mov ecx, eax
    pop eax
    ret

# Windows may place large windows partly off screen by default.
# EAX and EDI already include the frame. EDX points to the original title.
center_frame:
    mov ecx, [0x54efe4]
    sub ecx, edi
    sar ecx, 1
    push ecx
    mov ecx, [0x54efe0]
    sub ecx, eax
    sar ecx, 1
    push ecx
    push 0x04ca0000
    push edx
    push dword ptr [0x54efc0]
    push 0x40000
    call dword ptr [0x4ea3f8]
    jmp frame_created
.org 0xe9a00
.asciz "HUDScale"

# Scripts, the orthographic projection and the crosshair use logical
# coordinates. The window and 3D camera still use physical pixels.
set_hud:
    mov eax, [screenW]
    mov edx, [screenH]
    cmp dword ptr [0x54efb4], 0
    je store_hud
    pref_read 0x4e9a00
    cmp eax, 100
    je manual_scale
    cmp eax, 125
    je manual_scale
    cmp eax, 150
    je manual_scale
    cmp eax, 200
    je manual_scale
    # Auto targets a logical height of 720 and never scales below 100%.
    mov ecx, 720
    cmp dword ptr [clientH], ecx
    ja scale_width
    mov ecx, [clientH]
    jmp scale_width
manual_scale:
    mov ecx, eax
    imul eax, dword ptr [clientH], 100
    xor edx, edx
    div ecx
    mov ecx, eax
    # The original interface needs at least 640 x 480.
    cmp ecx, 480
    jae scale_width
    mov ecx, 480
scale_width:
    mov eax, [clientW]
    mul ecx
    div dword ptr [clientH]
    mov edx, ecx
    mov [screenW], eax
    mov [screenH], edx
store_hud:
    mov [logicalW], eax
    mov [logicalH], edx
    ret
.org 0xe9b00
.asciz "user32.dll"
.org 0xe9b10
.asciz "SetWindowLongA"
.org 0xe9b20
.asciz "SetWindowPos"
.org 0xe9b30
.asciz "AdjustWindowRectEx"
.org 0xe9b50
.asciz "GetWindowRect"

# Reserve width -2 to apply preferences to the current window.
# Other calls follow the original setViewport convention.
viewport_command:
    cmp dword ptr [esp+4], -2
    je apply_display
    push dword ptr [esp+12]
    push dword ptr [esp+12]
    push dword ptr [esp+12]
    call set_viewport
    add esp, 12
    xor eax, eax
    ret

.equ hwnd, 0x54efb4
.equ target, -16
.equ previous, -32
.equ set_style, -36
.equ set_position, -40
.equ adjust_frame, -44
.equ old_style, -48
.equ requested_h, -52
.macro user_api name
    push \name
    push esi
    call dword ptr [0x4ea0a4]     # GetProcAddress
    test eax, eax
    jz apply_failed
.endm

apply_display:
    push ebp
    mov ebp, esp
    sub esp, 52
    push esi
    push edi
    push ebx
    mov edi, [hwnd]
    test edi, edi
    jz apply_failed
    push 0x4e9b00
    call dword ptr [0x4ea154]     # GetModuleHandleA
    mov esi, eax
    test esi, esi
    jz apply_failed
    user_api 0x4e9b10
    mov [ebp+set_style], eax
    user_api 0x4e9b20
    mov [ebp+set_position], eax
    user_api 0x4e9b30
    mov [ebp+adjust_frame], eax
    user_api 0x4e9b50
    lea ecx, [ebp+previous]
    push ecx
    push edi
    call eax
    test eax, eax
    jz apply_failed

    # Use the same resolution calculation and limits as at startup.
    call read_display
    mov eax, [screenW]
    mov dword ptr [ebp+target], 0
    mov dword ptr [ebp+target+4], 0
    mov [ebp+target+8], eax
    mov [ebp+target+12], edx
    mov [ebp+requested_h], edx
    call is_windowed
    mov ebx, 0x94000000          # WS_VISIBLE with popup style
    jne apply_frame
    mov ebx, 0x14ca0000          # WS_VISIBLE with the original frame
apply_frame:
    push 0x40000                 # WS_EX_APPWINDOW
    push 0
    push ebx
    lea eax, [ebp+target]
    push eax
    call [ebp+adjust_frame]
    test eax, eax
    jz apply_failed
    mov esi, [ebp+target+8]
    sub esi, [ebp+target]
    mov eax, [ebp+target+12]
    sub eax, [ebp+target+4]
    mov [ebp+target+12], eax

    push ebx
    push -16                     # GWL_STYLE
    push edi
    call [ebp+set_style]
    test eax, eax
    jz apply_failed
    mov [ebp+old_style], eax
    # Keep the same HWND, device context and OpenGL context.
    push 0x34                    # FRAMECHANGED | NOACTIVATE | NOZORDER
    push dword ptr [ebp+target+12]
    push esi
    push 1
    call dword ptr [metrics]
    sub eax, [ebp+target+12]
    sar eax, 1
    push eax
    push 0
    call dword ptr [metrics]
    sub eax, esi
    sar eax, 1
    push eax
    push 0
    push edi
    call [ebp+set_position]
    test eax, eax
    jz restore_frame
    lea eax, [ebp+target]
    push eax
    push edi
    call dword ptr [0x4ea3b0]     # GetClientRect
    test eax, eax
    jz restore_frame
    mov eax, [ebp+target+8]
    mov edx, [ebp+target+12]
    cmp eax, [screenW]
    jne restore_frame
    cmp edx, [ebp+requested_h]
    jne restore_frame
    mov [clientW], eax
    mov [clientH], edx
    xor ebx, ebx
    jmp refresh_menu

restore_frame:
    push dword ptr [ebp+old_style]
    push -16
    push edi
    call [ebp+set_style]
    mov eax, [ebp+previous+8]
    sub eax, [ebp+previous]
    mov ecx, [ebp+previous+12]
    sub ecx, [ebp+previous+4]
    push 0x34
    push ecx
    push eax
    push dword ptr [ebp+previous+4]
    push dword ptr [ebp+previous]
    push 0
    push edi
    call [ebp+set_position]
apply_failed:
    mov ebx, 1
refresh_menu:
    push 0
    push 480
    push 640
    call set_viewport
    add esp, 12
    mov eax, ebx
    pop ebx
    pop edi
    pop esi
    leave
    ret
.org archive_offset, 0x90
    .asciz "MGM-Fixes.rbx"
.org 0xe9e00, 0x90
