/*
 * SSDT-ALIB (ALIBFIX) rev 0x00000005 — 2026-12-28
 *
 * 演进：rev2/rev3 修 ACAD._PSR(ALIB 0x01)；rev4 直调 \_SB.A018(0x14/0x15/0x16) 写 DPTC
 * 三档（SPL/FPPT/SPPT = 28000/45000/35000 = 固件 “Performance” 预设），避开 A032 无返回值报错。
 *
 * rev5：把功耗墙交还 Fn+X 硬件键（EC 的 FTVL：1=Balance 15W / 2=Performance 28W）：
 *   - EC0._Q16(Fn+X) → THMM(FTVL) → ALIB(0x0C, DPTI)，DPTI 里带的就是固件该档的 MSID/MSDV。
 *   - ALF0==0（开机默认）：一律强制 Performance 三档（与 rev4 相同）；一旦看到请求值 0x6D60（Performance SPL）
 *     就置 ALF0=1，表示“用户已经用 Fn+X 接管”，之后完全按 EC 请求的数值写（Balance 15000/30000/25000 ↔ Performance）。
 *   - 之后 Fn+X 即 15W(平衡) ↔ 28W(性能) 切换。开机默认仍是 28W，不回归。
 *
 * 重新编译：iasl -ve -p SSDT-ALIB SSDT-ALIB.dsl
 */
DefinitionBlock ("", "SSDT", 2, "DRIP", "ALIBFIX", 0x00000005)
{
    External (_SB_.XLIB, MethodObj)
    External (_SB_.A018, MethodObj)

    Scope (_SB)
    {
        Name (ALF0, Zero)

        Method (ALIB, 2, Serialized)
        {
            If (_OSI ("Darwin"))
            {
                If ((Arg0 == 0x01))
                {
                    Return (Zero)
                }

                If ((Arg0 == 0x0C))
                {
                    Local0 = DerefOf (Arg1 [0x02])
                    If (((Local0 == 0x05) || (Local0 == 0x06) || (Local0 == 0x07)))
                    {
                        Local1 = DerefOf (Arg1 [0x03])
                        Local1 = Local1 | (DerefOf (Arg1 [0x04]) << 0x08)
                        Local1 = Local1 | (DerefOf (Arg1 [0x05]) << 0x10)
                        Local1 = Local1 | (DerefOf (Arg1 [0x06]) << 0x18)

                        If (((ALF0 == Zero) && (Local0 == 0x05)) && (Local1 == 0x6D60))
                        {
                            ALF0 = One
                        }

                        If ((Local0 == 0x05))
                        {
                            Local3 = 0x14
                        }
                        ElseIf ((Local0 == 0x06))
                        {
                            Local3 = 0x15
                        }
                        Else
                        {
                            Local3 = 0x16
                        }

                        If ((ALF0 == Zero))
                        {
                            If ((Local0 == 0x05))
                            {
                                Local1 = 0x6D60
                            }
                            ElseIf ((Local0 == 0x06))
                            {
                                Local1 = 0xAFC8
                            }
                            Else
                            {
                                Local1 = 0x88B8
                            }
                        }

                        Local2 = Buffer (0x18) {}
                        Store ((Local1 & 0xFF), Index (Local2, 0x00))
                        Store (((Local1 >> 0x08) & 0xFF), Index (Local2, 0x01))
                        Store (((Local1 >> 0x10) & 0xFF), Index (Local2, 0x02))
                        Store (((Local1 >> 0x18) & 0xFF), Index (Local2, 0x03))
                        A018 (Local3, Local2)
                        Return (Zero)
                    }

                    XLIB (0x0C, Arg1)
                    Return (Zero)
                }
            }

            XLIB (Arg0, Arg1)
            Return (Zero)
        }
    }
}
