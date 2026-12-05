function [iso_utc, file_stamp] = aoi_utc_now()
%AOI_UTC_NOW Horario UTC explicito, independente do fuso local da maquina.
% iso_utc: 2026-09-28T00:00:00Z; file_stamp: 20260928T000000Z.
if exist('OCTAVE_VERSION','builtin')
    utc = gmtime(time());
    iso_utc = strftime('%Y-%m-%dT%H:%M:%SZ',utc);
    file_stamp = strftime('%Y%m%dT%H%M%SZ',utc);
else
    utc = datetime('now','TimeZone','UTC');
    utc.Format = 'yyyy-MM-dd''T''HH:mm:ss''Z''';
    iso_utc = char(utc);
    utc.Format = 'yyyyMMdd''T''HHmmss''Z''';
    file_stamp = char(utc);
end
end
