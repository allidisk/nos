pragma Singleton
import QtQuick

// The little drawing on top of each kind of space, and in the messages. 100 x 100, dark on clear.
QtObject {
    function svg(kind) {
        const line = 'stroke="#26282e" stroke-width="8" stroke-linecap="round" stroke-linejoin="round"';
        const pen = 'fill="none" ' + line;
        const art = ({
            start: '<path d="M30 80V20l44 16-44 16" ' + pen + '/>',
            sticker: '<path d="M26 22h48v34L56 76H26z" fill="#ffffff" ' + line + '/><path d="M74 56H56v20" ' + pen + '/>',
            two: '<path d="M16 30h36v26L38 70H16z" fill="#ffffff" ' + line + '/><path d="M48 34h36v26L70 74H48z" fill="#ffffff" ' + line + '/>',
            gust: '<path d="M14 38h50a12 12 0 1 0-12-12M14 56h62a12 12 0 1 1-12 12M14 74h30" ' + pen + '/>',
            trade: '<path d="M18 36h56l-12-12M82 64H26l12 12" ' + pen + '/>',
            card: '<rect x="28" y="16" width="44" height="66" rx="8" fill="#ffffff" ' + line + '/><path d="M42 40l8-8 8 8-8 8z" fill="#26282e"/>',
            surprise: '<path d="M34 34a16 16 0 1 1 22 14c-4 2-6 5-6 10" ' + pen + '/><circle cx="50" cy="78" r="5" fill="#26282e"/>'
        })[kind] ?? "";
        return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">' + art + '</svg>';
    }
    function url(kind) { return "data:image/svg+xml," + encodeURIComponent(svg(kind)); }
}
