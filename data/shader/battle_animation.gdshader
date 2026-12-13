shader_type canvas_item;

// 阵营与调色 (0=我方蓝, 1=敌方红, 2=友军绿)
uniform int team = 0;
uniform bool enemy_palette = false;
uniform bool ally_palette = false;
uniform vec4 team_colors[12];

// 受击闪白强度
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;

// 绿色背景抠除
uniform bool remove_background = true;

// 天气环境调色与方向轮廓光（默认 weather_strength=0.0 保持原图不变）。
uniform float weather_strength = 0.0;
uniform vec4 weather_tint = vec4(1.0, 1.0, 1.0, 0.0);
uniform vec4 weather_rim = vec4(1.0, 0.92, 0.68, 0.0);
uniform float weather_rim_dir = -1.0;
uniform float facing_sign = 1.0;

// 背景颜色（战斗动画全屏贴图 168, 208, 160）
const vec3 BG_COLOR = vec3(168.0, 208.0, 160.0) / 255.0;
const float BG_TOLERANCE = 0.02;

bool is_bg_texel(vec4 s) {
    if (s.a <= 0.01) {
        return true;
    }
    if (remove_background && distance(s.rgb, BG_COLOR) < BG_TOLERANCE) {
        return true;
    }
    return false;
}

void fragment() {
    vec4 color = texture(TEXTURE, UV);
    vec3 c = color.rgb;

    // ========================================
    // 1. 抠除绿色背景
    // ========================================
    if (remove_background) {
        if (distance(c, BG_COLOR) < BG_TOLERANCE) {
            color.a = 0.0;
        }
    }

    // 2. 精确匹配当前图集登记的阵营色，保留其他像素。
    bool green_team = ally_palette || team == 2;
    bool red_team = enemy_palette || team == 1;
    if (green_team || red_team) {
        vec3 shadow = (green_team ? vec3(35.0, 105.0, 43.0) : vec3(144.0, 40.0, 40.0)) / 255.0;
        vec3 middle = (green_team ? vec3(58.0, 178.0, 65.0) : vec3(208.0, 56.0, 56.0)) / 255.0;
        vec3 highlight = (green_team ? vec3(76.0, 235.0, 85.0) : vec3(248.0, 104.0, 104.0)) / 255.0;
        for (int i = 0; i < 12; i++) {
            vec4 entry = team_colors[i];
            if (entry.w < 0.0) {
                break;
            }
            if (distance(c, entry.rgb) < 0.002) {
                c = entry.w <= 0.5 ? mix(shadow, middle, entry.w * 2.0)
                                   : mix(middle, highlight, entry.w * 2.0 - 1.0);
                break;
            }
        }
    }

    // ========================================
    // 3. 天气环境调色与 1px 像素级方向轮廓光
    // ========================================
    if (weather_strength > 0.001 && color.a > 0.01) {
        c = mix(c, c * weather_tint.rgb, clamp(weather_tint.a, 0.0, 0.85));
        if (weather_rim.a > 0.01) {
            float uv_step_x = weather_rim_dir * facing_sign * TEXTURE_PIXEL_SIZE.x;
            vec2 sample_uv_x = UV + vec2(uv_step_x, 0.0);
            vec2 sample_uv_y = UV + vec2(0.0, -TEXTURE_PIXEL_SIZE.y);
            bool rim_x = abs(weather_rim_dir) > 0.15 && sample_uv_x.x >= 0.0 && sample_uv_x.x <= 1.0
                && is_bg_texel(texture(TEXTURE, sample_uv_x));
            bool rim_y = sample_uv_y.y >= 0.0 && is_bg_texel(texture(TEXTURE, sample_uv_y));
            if (rim_x || rim_y) {
                float rim_weight = weather_rim.a * (rim_x ? 1.0 : 0.65);
                c = mix(c, weather_rim.rgb, clamp(rim_weight, 0.0, 0.68));
            }
        }
    }

    // ========================================
    // 4. 受击闪白
    // ========================================
    c = mix(c, vec3(1.0), flash_amount);

    // ========================================
    // 5. 输出
    // ========================================
    COLOR = vec4(c, color.a);
}
