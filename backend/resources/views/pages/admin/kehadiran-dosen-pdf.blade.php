<!DOCTYPE html>
<html lang="id">
<head>
    <meta charset="utf-8">
    <title>Rekap Kehadiran {{ $course->name }}</title>
    <style>
        @page { margin: 28px 30px; }
        body { font-family: DejaVu Sans, sans-serif; color: #1e293b; font-size: 10px; }
        h1 { margin: 0 0 4px; font-size: 18px; }
        h2 { margin: 0 0 14px; font-size: 12px; color: #475569; }
        .generated-at { margin-bottom: 18px; color: #64748b; font-size: 9px; }
        table { width: 100%; border-collapse: collapse; }
        thead { display: table-header-group; }
        th, td { padding: 7px 8px; border: 1px solid #cbd5e1; text-align: left; }
        th { background: #f1f5f9; font-weight: bold; }
        tr { page-break-inside: avoid; }
        .empty { padding: 18px; color: #64748b; text-align: center; }
    </style>
</head>
<body>
    <h1>Rekap Kehadiran Mahasiswa</h1>
    <h2>{{ $course->name }} ({{ $course->code }})</h2>
    <div class="generated-at">Dibuat pada {{ $generatedAt->format('d/m/Y H:i') }} WIB</div>

    <table>
        <thead>
            <tr>
                <th>Nama</th>
                <th>NIM</th>
                <th>Tanggal Sesi</th>
                <th>Waktu Hadir</th>
                <th>Status</th>
            </tr>
        </thead>
        <tbody>
            @forelse($attendances as $item)
                <tr>
                    <td>{{ $item->student->name }}</td>
                    <td>{{ $item->student->nim }}</td>
                    <td>{{ $item->session->created_at->format('d/m/Y') }}</td>
                    <td>{{ $item->attended_at?->format('H:i') ?? '-' }}</td>
                    <td>{{ ucfirst($item->status) }}</td>
                </tr>
            @empty
                <tr>
                    <td colspan="5" class="empty">Belum ada data kehadiran.</td>
                </tr>
            @endforelse
        </tbody>
    </table>
</body>
</html>
