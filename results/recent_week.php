<?php

/**
 * 返回最近一周内（默认 7 天）的若干条测速记录，供经典测速页表格展示。
 */

error_reporting(0);
header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store, no-cache, must-revalidate, max-age=0');

require_once 'telemetry_settings.php';
require_once 'telemetry_db.php';

$rows = getRecentSpeedtestUsersLastWeek(10, 7);

if ($rows === false) {
    echo json_encode(['ok' => false, 'rows' => []]);
    exit;
}

/**
 * 对公网展示的客户端 IP 进行脱敏（保留前缀，遮盖主机段）。
 *
 * @param string $ip 原始 IP
 * @return string
 */
function maskClientIpForDisplay($ip)
{
    $ip = trim((string) $ip);
    if ($ip === '') {
        return '';
    }
    if (filter_var($ip, FILTER_VALIDATE_IP, FILTER_FLAG_IPV4)) {
        $parts = explode('.', $ip);
        return $parts[0] . '.' . $parts[1] . '.*.*';
    }
    if (filter_var($ip, FILTER_VALIDATE_IP, FILTER_FLAG_IPV6)) {
        $parts = explode(':', $ip);
        return implode(':', array_slice($parts, 0, 3)) . '::*';
    }
    return '***';
}

if (isset($redact_ip_addresses) && true === $redact_ip_addresses) {
    foreach ($rows as $i => $_) {
        $rows[$i]['ip'] = '0.0.0.0';
    }
} elseif (isset($mask_recent_ips) && true === $mask_recent_ips) {
    foreach ($rows as $i => $_) {
        $rows[$i]['ip'] = maskClientIpForDisplay(isset($rows[$i]['ip']) ? $rows[$i]['ip'] : '');
    }
}

echo json_encode(['ok' => true, 'rows' => $rows], JSON_UNESCAPED_UNICODE);
