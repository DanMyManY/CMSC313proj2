# double.s - Reads a number from stdin, doubles it, prints "The double is: N"
# Assemble: gcc -o double double.s -no-pie
# Run:      ./double   (then type a number and press Enter)

    .section .data
prompt_msg:
    .string "The double is: "
prompt_len = . - prompt_msg - 1    # length without null terminator

newline:
    .byte 10                        # '\n'

    .section .bss
    .lcomm input_buf, 32            # buffer for reading input string
    .lcomm output_buf, 32           # buffer for writing output number string

    # Mark stack as non-executable (suppresses linker warning)
    .section .note.GNU-stack,"",@progbits

    .section .text
    .globl main

# ─────────────────────────────────────────────
# main: entry point
# ─────────────────────────────────────────────
main:
    pushq %rbp
    movq  %rsp, %rbp

    # ── read from stdin ──────────────────────
    # ssize_t read(0, input_buf, 32)
    movq  $0,           %rax        # syscall: read
    movq  $0,           %rdi        # fd: stdin
    leaq  input_buf(%rip), %rsi     # buffer
    movq  $32,          %rdx        # max bytes
    syscall
    # rax = bytes read (includes newline)

    # ── convert ASCII string → integer ───────
    leaq  input_buf(%rip), %rsi     # pointer to string
    call  atoi_func                 # result in %rax

    # ── double the number ────────────────────
    addq  %rax, %rax                # rax = rax * 2  (or use: imulq $2, %rax)

    movq  %rax, %r12                # save doubled value

    # ── print "The double is: " ──────────────
    movq  $1,           %rax        # syscall: write
    movq  $1,           %rdi        # fd: stdout
    leaq  prompt_msg(%rip), %rsi
    movq  $prompt_len,  %rdx
    syscall

    # ── convert integer → ASCII string ───────
    movq  %r12, %rdi
    leaq  output_buf(%rip), %rsi
    call  itoa_func                 # returns byte length in %rax

    # ── print the number ─────────────────────
    movq  %rax,         %rdx        # length returned by itoa_func
    movq  $1,           %rax        # syscall: write
    movq  $1,           %rdi        # fd: stdout
    leaq  output_buf(%rip), %rsi
    syscall

    # ── print newline ────────────────────────
    movq  $1,           %rax
    movq  $1,           %rdi
    leaq  newline(%rip), %rsi
    movq  $1,           %rdx
    syscall

    # ── exit(0) ──────────────────────────────
    movq  $60,  %rax
    xorq  %rdi, %rdi
    syscall

# ─────────────────────────────────────────────
# atoi_func: convert null/newline-terminated ASCII decimal string to integer
#   in:  %rsi = pointer to string
#   out: %rax = integer value
# ─────────────────────────────────────────────
atoi_func:
    xorq  %rax, %rax                # accumulator = 0
    xorq  %rcx, %rcx                # sign flag (0 = positive)

    # check for leading '-' also known as negative
    movb  (%rsi), %bl
    cmpb  $'-', %bl
    jne   atoi_loop
    incq  %rsi
    movq  $1, %rcx                  # negative flag

atoi_loop:
    movb  (%rsi), %bl               # load next byte
    cmpb  $'0', %bl                 # below '0'?
    jl    atoi_done
    cmpb  $'9', %bl                 # above '9'?
    jg    atoi_done

    imulq $10, %rax                 # accumulator *= 10
    movzbq %bl, %rbx
    subq  $'0', %rbx                # digit value
    addq  %rbx, %rax                # accumulator += digit

    incq  %rsi
    jmp   atoi_loop

atoi_done:
    testq %rcx, %rcx
    jz    atoi_ret
    negq  %rax                      # apply sign

atoi_ret:
    ret

# ─────────────────────────────────────────────
# itoa_func: convert signed 64-bit integer to decimal ASCII string
#   in:  %rdi = integer value
#        %rsi = pointer to output buffer (must be ≥ 21 bytes)
#   out: %rax = number of characters written
# ─────────────────────────────────────────────
itoa_func:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    movq  %rdi, %r12                # value
    movq  %rsi, %r13                # output buffer start
    xorq  %r14, %r14                # negative flag

    # handle 0 explicitly
    testq %r12, %r12
    jnz   itoa_nonzero
    movb  $'0', (%r13)
    movq  $1,   %rax
    jmp   itoa_exit

itoa_nonzero:
    # handle negative
    jns   itoa_positive
    movq  $1,   %r14
    negq  %r12

itoa_positive:
    # build digits in reverse into a temp area on the stack
    subq  $24,  %rsp                # local temp buffer
    movq  %rsp, %rbx               # rbx = temp pointer
    xorq  %rcx, %rcx               # digit count

itoa_digit_loop:
    xorq  %rdx, %rdx
    movq  %r12, %rax
    movq  $10,  %r8
    divq  %r8                       # rdx = remainder, rax = quotient
    movq  %rax, %r12
    addq  $'0', %rdx
    movb  %dl,  (%rbx,%rcx,1)
    incq  %rcx
    testq %r12, %r12
    jnz   itoa_digit_loop

    # prepend '-' if negative
    movq  %r13, %rsi                # destination
    xorq  %r8,  %r8                # output index
    testq %r14, %r14
    jz    itoa_copy
    movb  $'-', (%rsi,%r8,1)
    incq  %r8

itoa_copy:
    # copy digits in reverse order (they are stored LSD first)
    decq  %rcx
    movb  (%rbx,%rcx,1), %al
    movb  %al, (%rsi,%r8,1)
    incq  %r8
    testq %rcx, %rcx
    jnz   itoa_copy

    movq  %r8, %rax                 # return length

    addq  $24, %rsp                 # restore stack

itoa_exit:
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret