	.globl vx_mix
	.type vx_mix, @function
	.section .text,"ax",@progbits
__vcc_text.Lvmix_5f_cefff23dce90b3e1:
vx_mix:
	subq $56, %rsp
	cmpb $0, (%rsp)
	movq %rbx, 32(%rsp)
	movq %rbp, 24(%rsp)
	movq %r12, 16(%rsp)
	movq %r13, 8(%rsp)
	movq %rdi, %rax
	movq %rax, %r12
	movq %rsi, %rax
	movq %rax, %r13
	lea .Lvmix_5f_cefff23dce90b3e1_0_1(%rip), %r11
	jmp *%r11
.Lvmix_5f_cefff23dce90b3e1_0_1:
	movq $0, %rax
	movq %rax, %rbp
	movq $0, %rax
	movq %rax, %rbx
	movq $0, %rax
	movq %rax, %rbp
	movq $0, %rax
	movq %rax, %rbx
	movq $0, %rax
	movq %rax, %rbx
	movq $0, %rax
	movq %rax, %rbp
	movq %r12, %rax
	lea 48(%rsp), %rcx
	movq %rax, (%rcx)
	movq %r13, %rax
	lea 40(%rsp), %rcx
	movq %rax, (%rcx)
	lea .Lvmix_5f_cefff23dce90b3e1_0_0(%rip), %r11
	jmp *%r11
.Lvmix_5f_cefff23dce90b3e1_0_0:
	lea 48(%rsp), %rcx
	movq (%rcx), %rax
	movq %rax, %rbp
	lea 40(%rsp), %rcx
	movq (%rcx), %rax
	movq %rax, %rbx
	movq %rbx, %rcx
	movq %rbp, %rax
	addq %rcx, %rax
	movq %rax, %rbx
	movq %rbx, %rax
	movq %rax, %rbp
	lea 40(%rsp), %rcx
	movq (%rcx), %rax
	movq %rax, %rbx
	movq $3, %rcx
	movq %rbx, %rax
	shlq %cl, %rax
	movq %rax, %rbx
	movq %rbx, %rcx
	movq %rbp, %rax
	xorq %rcx, %rax
	movq %rax, %rbx
	movq %rbx, %rax
	movq %rax, %rbp
	movq %rbp, %rax
	movq 32(%rsp), %rbx
	movq 24(%rsp), %rbp
	movq 16(%rsp), %r12
	movq 8(%rsp), %r13
	addq $56, %rsp
	ret
.Lvmix_5f_cefff23dce90b3e1_0_end:
	.size vx_mix, .Lvmix_5f_cefff23dce90b3e1_0_end-vx_mix
	.size __vcc_text.Lvmix_5f_cefff23dce90b3e1, 0
	.section .note.GNU-stack,"",@progbits

	.section .note.vcc.unit,"",@note
	.balign 4
	.long 4
	.long 125
	.long 1
	.byte 86, 67, 67, 0
	.byte 118, 99, 99, 45, 117, 110, 105, 116, 45, 50, 0, 47, 116, 109, 112, 47
	.byte 118, 101, 114, 105, 102, 105, 101, 100, 95, 101, 120, 116, 101, 114, 110, 45
	.byte 112, 104, 97, 115, 101, 48, 47, 109, 105, 120, 46, 99, 0, 47, 116, 109
	.byte 112, 47, 118, 101, 114, 105, 102, 105, 101, 100, 95, 101, 120, 116, 101, 114
	.byte 110, 45, 112, 104, 97, 115, 101, 48, 47, 109, 105, 120, 46, 99, 0, 47
	.byte 0, 109, 105, 120, 95, 99, 101, 102, 102, 102, 50, 51, 100, 99, 101, 57
	.byte 48, 98, 51, 101, 49, 0, 57, 48, 53, 54, 48, 56, 51, 53, 100, 101
	.byte 97, 54, 98, 101, 56, 55, 0, 0, 0, 0, 0, 48, 0
	.balign 4
