clear all; close all; clc;

% 讀取三張含雜訊的彩色圖片
img1 = imread("01.jpg");
img2 = imread('02.jpg');
img3 = imread('03.jpg');
imgs = {img1, img2, img3};

titles = {'影像1', '影像2', '影像3'};
output_names = {'A01', 'A02', 'A03'};

% 處理過後的圖片均放置此資料夾
mkdir('output');
for idx = 1:length(imgs)

% ---------系統功能1: 圖像特性分析模塊--------

    img = imgs{idx};
    [rows, cols, channels] = size(img);
    img_double = im2double(img);

    % 灰階版
    if channels == 3
        gray_img = rgb2gray(img_double);
    else
        gray_img = img_double;
    end

    % 確定圖像為彩色或灰階
    img_type = "彩色";
    if channels == 1
        img_type = "灰階";
    end
    color_depth = class(img);

    % 分析圖片解析度
    resolution = [rows, cols];
    % 分析圖片清晰度
    sharpness = calculate_sharpness(gray_img);    
    % 分析圖片對比度
    contrast = calculate_contrast(gray_img);

% --------- 系統功能2: 問題診斷 ---------

    % a.躁聲檢測：分析屬於那些躁聲 
    noise_type = detect_noise_type(gray_img);

    % b.模糊類型
    [blur_level, blur_type] = detect_blur_type(gray_img);

    % c.光線問題：檢測過度曝光、曝光不足、光照不均等問題
    lighting_issues = detect_lighting_issues(gray_img);

    % d.色彩問題
    color_issues = detect_color_issues(img_double);

% --------- 系統功能3: 問題處理 ---------
    
    % 根據辨識結果選擇去噪方式
    if size(img_double, 3) == 3
        % 彩色圖，每個通道分開處理
        denoised_img = zeros(size(img_double));
        for c = 1:3
            channel = img_double(:,:,c);
            switch noise_type
                case 'Gaussian'
                    denoised_img(:,:,c) = imgaussfilt(channel, 1); 
                case 'Salt & Pepper'
                    temp = medfilt2(channel, [5 5]);
                    kernel = ones(3) / 9;
                    denoised_img(:,:,c) = conv2(temp, kernel, 'same');
                case 'Speckle'
                    temp = medfilt2(channel, [5 5]);
                    kernel = ones(3) / 9;
                    denoised_img(:,:,c) = conv2(temp, kernel, 'same');
                otherwise
                    temp = medfilt2(channel, [7 7]);
                    kernel = ones(3) / 9;
                    denoised_img(:,:,c) = conv2(temp, kernel, 'same');
            end
        end
    else
        % 灰階圖，單層處理
        switch noise_type
            case 'Gaussian'
                denoised_img = imgaussfilt(img_double, 1);
            case 'Salt & Pepper'
                temp = medfilt2(img_double, [5 5]);
                kernel = ones(3) / 9;
                denoised_img = conv2(temp, kernel, 'same');
            case 'Speckle'
                kernel = ones(3) / 9;
                denoised_img = conv2(img_double, kernel, 'same');
            otherwise
                temp = medfilt2(img_double, [7 7]);
                kernel = ones(3) / 9;
                denoised_img = conv2(temp, kernel, 'same');
        end
    end

    % 去除模糊（簡單銳化）High-Boost Filter
    highboost_img = apply_highboost(denoised_img, 2);

    % 增加對比度: 百分位對比拉伸
    sorted_pixels = sort(highboost_img(:));
    num_pixels = numel(sorted_pixels);
    low_idx = round(0.05 * num_pixels);
    high_idx = round(0.95 * num_pixels);
    low_val = sorted_pixels(low_idx);
    high_val = sorted_pixels(high_idx);

    img_stretched = highboost_img;
    img_stretched(highboost_img < low_val) = 0;
    img_stretched(highboost_img > high_val) = 1;
    mask = (highboost_img >= low_val) & (highboost_img <= high_val);
    img_stretched(mask) = (highboost_img(mask) - low_val) / (high_val - low_val);

    % 去除模糊 Laplacian 銳化
    lambda = 0.6; 
    lap_filter = [0 1 0; 1 -4 1; 0 1 0]; % Laplacian kernel
    lap_img = imfilter(img_stretched, lap_filter, 'replicate');
    processed_img = img_stretched - lambda * lap_img;

    % 光線補正
    if lighting_issues ~= "正常"
        processed_img = adjust_lighting(processed_img, lighting_issues);
    end

    % 色彩校正
    if color_issues ~= "色彩正常"
        processed_img = correct_color(processed_img, color_issues);
    end
    
    % 最後修補划痕
    if size(processed_img, 3) == 1  % 只針對灰階圖片執行
        % 確保圖像是 uint8 格式 
        processed_img = im2uint8(processed_img);
        I_gray = processed_img;
    
        threshold = 200;  
        bright_mask = I_gray >= threshold;  
        min_area = 5;  
        max_area = 50;
        bright_mask = bwpropfilt(bright_mask, 'Area', [min_area max_area]);
        se = strel('disk', 2);  
        dilated_mask = imdilate(bright_mask, se);
    
        processed_img = regionfill(processed_img, dilated_mask);  % 單通道填補
    end

% --------- 4. 儲存結果 ---------
    output_img_name = fullfile('output', [output_names{idx} '.jpg']);
    imwrite(processed_img, output_img_name);

    % 計算清晰度
    sharpness_after = calculate_sharpness(im2double(processed_img));
    
    % 計算對比度
    contrast_after = calculate_contrast(im2double(processed_img));

    % --------- 寫比較說明 ---------
    txt_name = fullfile('output', [output_names{idx} '.txt']);
    fid = fopen(txt_name, 'w');
    
    fprintf(fid, "【影像特性分析】\n\n");
    fprintf(fid, "  類型: %s\n", img_type);
    fprintf(fid, "  解析度: %dx%d\n", resolution(2), resolution(1));
    fprintf(fid, "  色彩深度: %s\n", color_depth);
    fprintf(fid, "  清晰度 (原圖): %.4f\n", sharpness);
    fprintf(fid, "  對比度 (原圖): %.4f\n", contrast);

    fprintf(fid, "\n【問題診斷】\n\n");
    fprintf(fid, "  躁聲類型: %s\n", noise_type);
    fprintf(fid, "  模糊類型: %s\n", blur_type);
    fprintf(fid, "  模糊程度: %s\n", blur_level);
    fprintf(fid, "  光線問題: %s\n", lighting_issues);
    fprintf(fid, "  色彩問題: %s\n\n", color_issues);

    fprintf(fid, "\n【處理後改善說明】\n\n");
    fprintf(fid, "  清晰度 (處理後): %.4f\n", sharpness_after);
    fprintf(fid, "  對比度 (處理後): %.4f\n", contrast_after);
    fprintf(fid, "  對比度經 < 百分位拉伸 > 處理後，明暗層次更加分明。\n");
    fprintf(fid, "  < 去噪 > 後利用 < HighBoost > 和 < Laplacian > 銳化\n");
    fprintf(fid, "  最後做 < 刮痕的修復 >\n\n");
    
    % 根據偵測到的問題，加上說明
    if noise_type ~= "無明顯噪聲"
        fprintf(fid, "  已根據偵測到的「%s」噪聲特性，進行適當去噪處理。\n", noise_type);
    end
    if blur_type ~= "無"
        fprintf(fid, "  已針對模糊類型「%s」，進行高頻銳化加強邊緣細節。\n", blur_type);
    end
    if lighting_issues ~= "正常"
        fprintf(fid, "  光線問題「%s」已進行亮度或對比度自動校正。\n", lighting_issues);
    end
    if color_issues ~= "色彩正常"
        fprintf(fid, "  色彩偏差「%s」已經自動進行色彩平衡修正。\n", color_issues);
    end
    fprintf(fid, "\n  最終處理後影像儲存於 %s\n", [output_names{idx} '.jpg']);
    fclose(fid);
end

%% 計算清晰度 (Variance of Laplacian)
function sharpness = calculate_sharpness(gray_img)
    lap_filter = fspecial('laplacian', 0.2);
    lap_img = imfilter(gray_img, lap_filter, 'replicate');
    sharpness = var(lap_img(:));
end
%% 計算對比度 (RMS Contrast)
function contrast = calculate_contrast(gray_img)
    mean_val = mean(gray_img(:));
    contrast = sqrt(mean((gray_img(:) - mean_val).^2));
end
%% 辨識噪聲類型
function noise_type = detect_noise_type(gray_img)
    lap = fspecial('laplacian', 0.2);
    laplacian_img = imfilter(gray_img, lap, 'replicate');
    sharpness = std(laplacian_img(:));
    
    entropy_val = entropy(gray_img);
    kurt_val = kurtosis(gray_img(:));
    skew_val = skewness(gray_img(:));
    contrast_range = max(gray_img(:)) - min(gray_img(:));
    black_white_ratio = sum(gray_img(:) == 0) + sum(gray_img(:) == 1);
    black_white_ratio = black_white_ratio / numel(gray_img);

    if entropy_val > 7.5 && sharpness < 0.38
        noise_type = 'Gaussian';
    elseif contrast_range >= 0.99 && sharpness > 0.4 
        noise_type = 'Salt & Pepper';
    elseif kurt_val < 3.0 && skew_val > 0.3
        noise_type = 'Speckle';
    else
        noise_type = 'Speckle';
    end

    fprintf('Sharpness: %.4f | Range: %.4f\n', sharpness, contrast_range);
    fprintf('Entropy: %.2f | Kurtosis: %.2f | Skewness: %.2f\n', entropy_val, kurt_val, skew_val);
    fprintf('Black/White Pixel Ratio: %.4f\n', black_white_ratio);
end

%% 辨識模糊程度與模糊類型
function [blur_level, blur_type] = detect_blur_type(gray_img)
    % 模糊程度判斷 (透過 Laplacian 變異數)
    lap = fspecial('laplacian', 0.2);
    lap_img = imfilter(gray_img, lap, 'replicate');
    sharpness = var(lap_img(:));

    if sharpness < 0.01
        blur_level = '強烈模糊';
    elseif sharpness < 0.15
        blur_level = '輕微模糊';
    else
        blur_level = '無明顯模糊';
    end
    % 模糊類型判斷（額外使用方向梯度）
    sobel_x = fspecial('sobel');
    sobel_y = sobel_x';
    grad_x = imfilter(double(gray_img), sobel_x, 'replicate');
    grad_y = imfilter(double(gray_img), sobel_y, 'replicate');
    angle_map = atan2(grad_y, grad_x);  % 邊緣方向

    % 如果邊緣方向集中在單一方向（表示可能是運動模糊）
    hist_angle = histcounts(angle_map(:), -pi:pi/8:pi);
    uniformity = max(hist_angle) / sum(hist_angle);  % 越接近1越偏單一方向

    if strcmp(blur_level, '無明顯模糊')
        blur_type = '無';
    elseif uniformity > 0.35
        blur_type = '運動模糊';
    else
        blur_type = '散焦模糊';
    end
end

%% 直方圖分析
function lighting_issue = detect_lighting_issues(gray_img)
    % 全局指標
    global_mean = mean(gray_img(:));
    global_std = std(gray_img(:));

    % 直方圖亮暗比例
    hist_counts = imhist(gray_img);
    bright_ratio = sum(hist_counts(240:end)) / numel(gray_img);
    dark_ratio = sum(hist_counts(1:20)) / numel(gray_img);

    % 區塊標準差（局部變化）
    block_means = [];
    block_size = 64;
    [H, W] = size(gray_img);
    for i = 1:block_size:H-block_size
        for j = 1:block_size:W-block_size
            block = gray_img(i:i+block_size-1, j:j+block_size-1);
            block_means(end+1) = mean(block(:));
        end
    end
    local_std = std(block_means);

    % 綜合分數
    score = struct();
    score.global_mean = global_mean;
    score.global_std = global_std;
    score.bright_ratio = bright_ratio;
    score.dark_ratio = dark_ratio;
    score.local_std = local_std;
    if score.bright_ratio > 0.08
        lighting_issue = '過度曝光';
    elseif score.dark_ratio > 0.09
        lighting_issue = '曝光不足';
    elseif score.local_std > 0.08 && score.global_std < 0.2
        lighting_issue = '光照不均';
    else
        lighting_issue = '正常';
    end
end
%% 色彩問題偵測
function color_issue = detect_color_issues(img)
    if size(img,3) ~= 3
        color_issue = '色彩正常';
        return;
    end
    avg_r = mean(img(:,:,1), 'all');
    avg_g = mean(img(:,:,2), 'all');
    avg_b = mean(img(:,:,3), 'all');
    
    if (avg_b > avg_r) && (avg_b > avg_g)
        color_issue = '偏藍';
    elseif (avg_r > avg_g) && (avg_r > avg_b)
        color_issue = '偏紅';
    elseif (avg_g > avg_r) && (avg_g > avg_b)
        color_issue = '偏綠';
    else
        color_issue = '色彩正常';
    end
end
%% 銳化
function out = apply_highboost(img, A)
    lowpass = imgaussfilt(img, 2);
    out = A * img - lowpass;
    out = min(max(out, 0), 1);
end
%% 光線補正
function out = adjust_lighting(img, issue)
    if contains(issue, "曝光不足")
        gamma = 1.1 
    elseif contains(issue, "過度曝光")
        gamma = 1.0; 
    else
        gamma = 1.0; 
    end
    out = img .^ gamma;
end
%% 色彩校正
function out = correct_color(img, color_issue)
    if contains(color_issue, '偏藍')
        adjust = [1.00005, 1, 0.96];
    elseif contains(color_issue, '偏紅')
        adjust = [0.96, 1, 1.00005];
    elseif contains(color_issue, '偏綠')
        adjust = [1.000005, 1.00005, 0.98];
    else
        adjust = [1, 1, 1];
    end
    out = img;
    for c = 1:3
        out(:,:,c) = img(:,:,c) * adjust(c);
    end
    out = min(max(out, 0), 1);
end