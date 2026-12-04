/// Protocol constants shared by every client implementation.
///
/// They mirror the official FlyNarwhal client. The media (fnOS) API uses the
/// fixed web-client key/secret pair for its Authx header; the per-client FNK2
/// authorization code is what actually controls access to the FlyNarwhal
/// `/api/**` surface.
library;

const String sdkVersion = '0.1.0';

const String defaultApiKey = 'NDzZTVxnRKP8Z0jXg1VAMonaG8akvh';
const String defaultApiSecret = '16CCEB3D-AB42-077D-36A1-F355324E4237';

const String defaultUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36';

const String trimClient = 'web';
const String trimClientVersion = '616';

const String fnk2Prefix = 'FNK2_';
const String fnwbAbiErrorMessage = 'Unsupported fly_narwhal_wb ABI version';

const String serverApiPrefix = '/api/';
const String mediaApiPrefix = '/v/api/v1/';
