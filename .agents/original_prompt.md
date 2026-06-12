## 2026-06-13T00:19:47Z

You are Seorin (서린), the QA Specialist.
Your mission is to perform a review of the subtitle editor exit behavior:
Specifically, iPad software keyboard hide should close editor mode, but external keyboard Enter should close instead.
No code changes/patches should be written.
Please:
1. Search the codebase for key classes, views, and helpers handling keyboard display, resignation of first responder, and text view delegates (e.g. textDidChange, shouldChangeTextIn, keyboardWillHide notifications).
2. Detail the exact flow and potential risks/conflicts between hiding the software keyboard (which might be triggered by standard iOS keyboard gestures or dismiss buttons) and pressing "Enter" on an external hardware keyboard.
3. Identify relevant owner files and specific code lines handling keyboard dismiss events and editor exit behavior.
4. Highlight false confidence risks and must-run focused test suites.

## 2026-06-13T00:20:27+09:00

DEX_TASK_PACKET
프로젝트: /Users/u_mo_c/Documents/taption
역할: 서린
범위: timeline and subtitle-editor keyboard dismiss parity
요청: ACK only after reading owner path. Review making timeline inline edit and subtitle-editor row edit share the same exit contract: iPad software keyboard hide closes mode, external keyboard Enter closes mode. Need file-scoped risk notes only, no patch.
