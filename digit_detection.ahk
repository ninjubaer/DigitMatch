#include C:\Github\natromacrodev\lib\Gdip_All.ahk
Class DigitDetection {
    static dll := ""
    static Init(templateDir := A_ScriptDir "\templates") {
        this.dll := A_ScriptDir "\digit_detection" . A_PtrSize * 8 . ".dll"
        if !DllCall("LoadLibrary", "str", this.dll, "ptr")
            throw Error("Could not load " this.dll)
        v := this.version()
        if (v != 0)
            throw Error("Wrong digit_detection DLL version (" v ", need 0.0.0)")
        this.set_params()
        this.clear_templates()
        loop files templateDir "\*.png" {
            ch := SubStr(A_LoopFileName, 1, 1)
            pBmp := Gdip_CreateBitmapFromFile(A_LoopFileFullPath)
            w := Gdip_GetImageWidth(pBmp), h := Gdip_GetImageHeight(pBmp)
            Gdip_LockBits(pBmp, 0, 0, w, h, &stride, &scan0, &bd, 1)
            r := this.add_template(ch, scan0, stride, w, h)
            Gdip_UnlockBits(pBmp, &bd)
            Gdip_DisposeImage(pBmp)
            if (r < 0)
                MsgBox "Template " A_LoopFileName " rejected (" r ")"
        }
        return this.template_count
    }
    static version() {
        return DllCall(this.dll "\version", "Cdecl Int")
    }
    static set_params(darkThreshold := 60, brightThreshold := 240, nearDist := 3, darkImageThreshold := 100, brightImageThreshold := 200) {
        DllCall(this.dll "\set_params", "Int", darkThreshold, "Int", brightThreshold, "Int", nearDist
            , "Int", darkImageThreshold, "Int", brightImageThreshold, "Cdecl")
    }
    static clear_templates() => DllCall(this.dll "\clear_templates", "Cdecl")
    static template_count => DllCall(this.dll "\template_count", "Cdecl Int")
    static get_template_width(ch) => DllCall(this.dll "\get_template_width", "Int", Ord(ch), "Cdecl Int")
    static get_template_height(ch) => DllCall(this.dll "\get_template_height", "Int", Ord(ch), "Cdecl Int")
    static get_template_dimensions(ch, &width, &height) => DllCall(this.dll "\get_template_dimensions", "Int", Ord(ch), "Int*", &width:=0, "Int*", &height:=0, "Cdecl Int")
    static add_template(ch, scan0, stride, width, height) => DllCall(this.dll "\add_template", "Int", Ord(ch), "Ptr", scan0, "Int", stride
        , "Int", width, "Int", height, "Cdecl Int")
    static read_char(scan0, stride, width, height, x, y, maxShift, &outScore, &outX, &outY) => DllCall(this.dll "\read_char", "Ptr", scan0, "Int", stride, "Int", width, "Int", height
        , "Int", x, "Int", y, "Int", maxShift
        , "Int*", &outScore:=0, "Int*", &outX:=0, "Int*", &outY:=0, "Cdecl Int")
    static find_char(ch, scan0, stride, width, height, region_x, region_y, region_width, region_height, &outX, &outY) => DllCall(this.dll "\find_char", "Int", Ord(ch), "Ptr", scan0, "Int", stride, "Int", width, "Int", height
        , "Int", region_x, "Int", region_y, "Int", region_width, "Int", region_height
        , "Int*", &outX:=0, "Int*", &outY:=0, "Cdecl Int")

    static ReadMultiplier(pBitmap, sx, sy, sw, sh, minScore := 850) {
        Gdip_LockBits(pBitmap, sx, sy, sw, sh, &stride:=0, &scan0:=0, &bd:=0, 1)
        result := this._Read(scan0, stride, sw, sh, minScore)
        Gdip_UnlockBits(pBitmap, &bd)
        return result
    }
    static _Read(scan0, stride, w, h, minScore) {
        static x_template_width := this.get_template_width("x")
        s := this.find_char("x", scan0, stride, w, h, 0, 0, w, h, &ax := 0, &ay := 0)
        if (s < minScore)
            return 

        digits := ""
        nx := ax + x_template_width - 2
        ny := ay - 3
        loop 3 {
            ch := this.read_char(scan0, stride, w, h, nx, ny, 3
                , &score := 0, &ox := 0, &oy := 0)
            if (ch = "")
                break
            if (score < minScore)
                break
            digits .= Chr(ch)
            nx := ox + this.get_template_width(ch) - 2
            ny := oy - 3
        }
        return digits
    }
    
}
pToken := Gdip_Startup()
c:=DigitDetection.Init(A_ScriptDir "\templates")

CoordMode "Mouse", "Screen"
CoordMode "Pixel", "Screen"

F1:: {
    MouseGetPos &mx, &my
    pBM := Gdip_BitmapFromScreen(mx "|" my - 30 "|" 50 "|" 50)
    Gdip_SetBitmapToClipboard(pBM)
    mult := DigitDetection.ReadMultiplier(pBM, 0, 0, Gdip_GetImageWidth(pBM), Gdip_GetImageHeight(pBM))
    Gdip_DisposeImage(pBM)
    tooltip "Detected multiplier: " mult
}

F2:: {
    ; from clipboard
    pBM := Gdip_CreateBitmapFromClipboard()
    mult := DigitDetection.ReadMultiplier(pBM, 0, 0, Gdip_GetImageWidth(pBM), Gdip_GetImageHeight(pBM))
    Gdip_DisposeImage(pBM)
    msgbox mult
}