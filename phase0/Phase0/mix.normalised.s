	.globl vx_mix
	.type vx_mix, @function
	.text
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
	jmp .Lvmix_5f_cefff23dce90b3e1_0_1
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
	movq %rax, 48(%rsp)
	movq %r13, %rax
	movq %rax, 40(%rsp)
	jmp .Lvmix_5f_cefff23dce90b3e1_0_0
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
	.section .note.GNU-stack,"",@progbits

