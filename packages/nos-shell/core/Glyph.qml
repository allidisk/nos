import QtQuick
import Nos.Core

// nOS drawings, tinted to any color. All original.
Image {
    property string name
    property color color: "#16181c"
    readonly property var solid: ({
        files: '<path d="M2 6a3 3 0 0 1 3-3h4l3 3h7a3 3 0 0 1 3 3v9a3 3 0 0 1-3 3H5a3 3 0 0 1-3-3z"/>',
        moon: '<path d="M20 14.5A8.5 8.5 0 0 1 9.5 4a8.5 8.5 0 1 0 10.5 10.5z"/>',
        store: '<path d="M4 8h16l1 11a3 3 0 0 1-3 3H6a3 3 0 0 1-3-3z"/><path d="M8 9V7a4 4 0 0 1 8 0v2h-2.400V7a1.600 1.600 0 0 0-3.200 0v2z"/>',
        dots: '<circle cx="5" cy="12" r="2.2"/><circle cx="12" cy="12" r="2.2"/><circle cx="19" cy="12" r="2.2"/>',
        play: '<path d="M7 4.500 19.500 12 7 19.500z"/>',
        heartfull: '<path d="M12 21C4.500 15.500 2 12.500 2 8.500a5.300 5.300 0 0 1 10-2.300 5.300 5.300 0 0 1 10 2.300c0 4-2.500 7-10 12.500z"/>',
        video: '<path d="M7 4.500 19.500 12 7 19.500z" stroke="currentColor"/>',
        app: '<rect x="3" y="3" width="8" height="8" rx="2.500"/><rect x="13" y="3" width="8" height="8" rx="4"/><rect x="3" y="13" width="8" height="8" rx="4"/><rect x="13" y="13" width="8" height="8" rx="2.500"/>'
    })
    readonly property var line: ({
        mic: '<rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5.500 11.500a6.500 6.500 0 0 0 13 0M12 18v3"/>',
        shuffle: '<path d="M3 7h3.500l10 10H21M3 17h3.500l3-3M13.500 10l3-3H21M18.500 4.500 21 7l-2.500 2.500M18.500 14.500 21 17l-2.500 2.500"/>',
        target: '<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="3.500"/>',
        ribbon: '<path d="M2 12c2.500-8 5-8 7 0s4.500 8 6.500 0 4-8 6.500 0"/>',
        radio: '<rect x="3" y="9" width="18" height="11" rx="3"/><path d="M6 9 17 3"/><circle cx="8.500" cy="14.500" r="2"/><path d="M14 13h4M14 16.500h4"/>',
        drop: '<path d="M12 3c4 5 6 8 6 11a6 6 0 0 1-12 0c0-3 2-6 6-11z"/>',
        fox: '<path d="M4 3.500 8.500 7q3.500-1 7 0L20 3.500V8q.3 2.800 2 5.500-5 .8-7.500 5.300-2.500 4-5 0Q7 14.300 2 13.500 3.700 10.800 4 8z"/><path d="M9 11.500v.1M15 11.500v.1"/>',
        bell: '<path d="M6 17v-6a6 6 0 0 1 12 0v6l2 1H4zM12 3v2M10.500 21.500h3"/>',
        timer: '<path d="M6 3h12M6 21h12M7.500 3c0 5 3.500 6 4.500 9-1 3-4.500 4-4.500 9M16.500 3c0 5-3.500 6-4.500 9 1 3 4.500 4 4.500 9"/>',
        watch: '<circle cx="12" cy="14" r="7.500"/><path d="M12 10.500V14M9.500 2.500h5M18.500 6.500 20 8"/>',
        globe: '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c-5 5-5 13 0 18M12 3c5 5 5 13 0 18"/>',
        flag: '<path d="M6 21V4h12l-3 4 3 4H6"/>',
        minus: '<path d="M5 12h14"/>',
        window: '<rect x="3" y="4" width="18" height="16" rx="3"/><path d="M3 9.500h18M6.500 6.800v.1"/>',
        record: '<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="3"/>',
        pen: '<path d="m4 20 1-4L16 5l3 3L8 19z"/><path d="M14 20h6"/>',
        book: '<path d="M12 6.500C10 4.500 7 4 3.500 4.500v14c3.500-.5 6.500 0 8.500 2 2-2 5-2.500 8.500-2v-14C17 4 14 4.500 12 6.500zM12 6.500v14"/>',
        calc: '<path d="M7.500 3.500v8M3.500 7.500h8M14 7.500h7M5 14.500l5.500 5.500M10.500 14.500 5 20M14 16h7M14 19.500h7"/>',
        erase: '<path d="M8.500 5H21v14H8.500L3 12zM11.500 9.500l5 5M16.500 9.500l-5 5"/>',
        ruler: '<path d="M3 8h18v8H3zM7 8v3M11 8v4M15 8v3M19 8v0"/>',
        weight: '<path d="M6 9h12l2.500 11h-17z"/><circle cx="12" cy="6" r="2.500"/>',
        thermo: '<path d="M10 13.500V5.500a2 2 0 0 1 4 0v8a4 4 0 1 1-4 0zM12 17v-6"/>',
        robot: '<rect x="4" y="8" width="16" height="12" rx="3"/><path d="M12 8V4M9 13v1.500M15 13v1.500M2 13v3M22 13v3"/>',
        pause: '<path d="M8 5v14M16 5v14"/>',
        nextone: '<path d="M6 5l9 7-9 7zM19 5v14"/>',
        prevone: '<path d="M18 5l-9 7 9 7zM5 5v14"/>',
        ahead: '<path d="M4 6l7 6-7 6zM13 6l7 6-7 6z"/>',
        behind: '<path d="M20 6l-7 6 7 6zM11 6l-7 6 7 6z"/>',
        full: '<path d="M4 9V4h5M15 4h5v5M20 15v5h-5M9 20H4v-5"/>',
        unfull: '<path d="M9 4v5H4M20 9h-5V4M15 20v-5h5M4 15h5v5"/>',
        crop: '<path d="M7 2v15h15M2 7h15v15"/>',
        turn: '<path d="M4 12a8 8 0 1 0 3-6.200M4 3v5h5"/>',
        flip: '<path d="M12 3v18M9 7 3 17h6zM15 7l6 10h-6z"/>',
        heart: '<path d="M12 20C5 15 3 12 3 8.800a4.500 4.500 0 0 1 9-1 4.500 4.500 0 0 1 9 1C21 12 19 15 12 20z"/>',
        light: '<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M2 12h2M20 12h2M5 5l1.500 1.500M17.500 17.500 19 19M19 5l-1.500 1.500M6.500 17.500 5 19"/>',
        wand: '<path d="M4 20 14 10M17 3v4M15 5h4M19 12v3M17.500 13.500h3M8 4v3M6.500 5.500h3"/>',
        words: '<rect x="3" y="5" width="18" height="14" rx="3"/><path d="M7 14h4M14 14h3M7 10h6"/>',
        camera: '<path d="M4 8h4l1.500-3h5L16 8h4v11H4z"/><circle cx="12" cy="13" r="3"/>',
        loop: '<path d="M5 13V9a3 3 0 0 1 3-3h11M16 3l3 3-3 3M19 11v4a3 3 0 0 1-3 3H5M8 21l-3-3 3-3"/>',
        speed: '<path d="M4 17a9 9 0 1 1 16 0M12 14l4-5"/>',
        term: '<path d="m4 7 5 5-5 5M12 18h8"/>',
        x: '<path d="M5 5l14 14M19 5 5 19"/>',
        wifi: '<path d="M3 9a13 13 0 0 1 18 0M7 13.5a7 7 0 0 1 10 0M12 18.5v.1"/>',
        wired: '<path d="M12 3v7M6 21v-5a2 2 0 0 1 2-2h8a2 2 0 0 1 2 2v5"/><path d="M9 3h6"/>',
        offline: '<path d="M4 4l16 16M3 9a13 13 0 0 1 5-3M12 18.5v.1"/>',
        sound: '<path d="M4 9v6h4l5 4V5L8 9z"/><path d="M17 9a4 4 0 0 1 0 6"/>',
        mute: '<path d="M4 9v6h4l5 4V5L8 9z"/><path d="M17 10l4 4M21 10l-4 4"/>',
        note: '<path d="M9 18V6l10-2v12"/><circle cx="6.5" cy="18" r="2.5"/><circle cx="16.5" cy="16" r="2.5"/>',
        power: '<path d="M12 3v8M6.5 7a8 8 0 1 0 11 0"/>',
        restart: '<path d="M20 12a8 8 0 1 1-3-6.2M20 3v5h-5"/>',
        person: '<circle cx="12" cy="8" r="4"/><path d="M4.500 20a7.500 7.500 0 0 1 15 0"/>',
        people: '<circle cx="9" cy="8" r="3.500"/><path d="M2.500 20a6.500 6.500 0 0 1 13 0"/><path d="M15.500 4.700a3.500 3.500 0 0 1 0 6.600M18 14.200a6.500 6.500 0 0 1 3.500 5.800"/>',
        clock: '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3.500 2"/>',
        gear: '<path d="M4 7h8M18 7h2M4 17h2M12 17h8"/><circle cx="15" cy="7" r="2.600"/><circle cx="9" cy="17" r="2.600"/>',
        game: '<rect x="3" y="7" width="18" height="11" rx="5.500"/><path d="M8 10.500v4M6 12.500h4M15.500 11.200v.1M17.500 13.800v.1"/>',
        lock: '<rect x="5" y="11" width="14" height="10" rx="3"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>',
        leave: '<path d="M14 4H6v16h8M10 12h11M17 8l4 4-4 4"/>',
        search: '<circle cx="11" cy="11" r="7"/><path d="m16.5 16.5 4 4"/>',
        battery: '<rect x="2" y="7" width="17" height="10" rx="3"/><path d="M22 11v2"/>',
        home: '<path d="M4 11.5 12 4l8 7.5V20H4z"/><path d="M10 20v-5h4v5"/>',
        desktop: '<rect x="3" y="4" width="18" height="12" rx="2.5"/><path d="M8 20h8M12 16v4"/>',
        doc: '<path d="M6 3h8l4 4v14H6z"/><path d="M9.5 12h5M9.5 16h5"/>',
        download: '<path d="M12 4v11M7.500 10.500 12 15l4.500-4.500M4 20h16"/>',
        picture: '<rect x="3" y="4" width="18" height="16" rx="3"/><circle cx="8.500" cy="9.500" r="1.600"/><path d="m4 18 5.500-5 4 3.500 3-2.500 4 3.500"/>',
        trash: '<path d="M4 7h16M9 7V4h6v3M6 7l1 14h10l1-14"/>',
        drive: '<rect x="3" y="6" width="18" height="12" rx="3"/><path d="M15 14h2.500"/>',
        eject: '<path d="M12 5 5 14h14zM5 19h14"/>',
        back: '<path d="M15 5l-7 7 7 7"/>',
        forward: '<path d="M9 5l7 7-7 7"/>',
        up: '<path d="M12 20V5M5.500 11.500 12 5l6.500 6.500"/>',
        grid: '<rect x="4" y="4" width="6" height="6" rx="1.500"/><rect x="14" y="4" width="6" height="6" rx="1.500"/><rect x="4" y="14" width="6" height="6" rx="1.500"/><rect x="14" y="14" width="6" height="6" rx="1.500"/>',
        list: '<path d="M4 6h16M4 12h16M4 18h16"/>',
        plus: '<path d="M12 5v14M5 12h14"/>',
        copy: '<rect x="8" y="8" width="12" height="12" rx="2.500"/><path d="M16 4H6.500A2.500 2.500 0 0 0 4 6.500V16"/>',
        cut: '<circle cx="6" cy="18" r="2.500"/><circle cx="18" cy="18" r="2.500"/><path d="M7.500 16 17 4M16.500 16 7 4"/>',
        paste: '<rect x="5" y="5" width="14" height="16" rx="2.500"/><path d="M9 5V3h6v2M9 12h6M9 16h4"/>',
        rename: '<path d="m4 20 1-4L16 5l3 3L8 19z"/>',
        info: '<circle cx="12" cy="12" r="9"/><path d="M12 11v5.500M12 7.500v.1"/>',
        undo: '<path d="M8 5 3.500 9.500 8 14"/><path d="M4 9.500h10a5.500 5.500 0 0 1 0 11H9"/>',
        check: '<path d="m5 13 4.500 4.500L19 7"/>',
        archive: '<rect x="4" y="3" width="16" height="18" rx="3"/><path d="M12 3v3M12 8.500v2M12 13v3"/>',
        code: '<path d="m8 7-5 5 5 5M16 7l5 5-5 5"/>',
        sort: '<path d="M4 7h14M4 12h10M4 17h6"/>'
    })
    readonly property string rgb: "rgb(" + Math.round(color.r * 255) + "," + Math.round(color.g * 255) + "," + Math.round(color.b * 255) + ")"
    sourceSize: Qt.size(width * 2, height * 2)
    fillMode: Image.PreserveAspectFit
    source: {
        const s = solid[name], l = line[name];
        if (!s && !l) return "";
        const style = s ? 'fill="' + rgb + '"' : 'fill="none" stroke="' + rgb + '" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"';
        return Settings.drawing('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" ' + style + '>' + (s ?? l).replace(/ stroke="currentColor"/g, "") + '</svg>');
    }
}
