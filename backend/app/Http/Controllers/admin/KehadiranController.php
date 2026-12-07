<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use App\Models\Attendance;
use Barryvdh\DomPDF\Facade\Pdf;
use Illuminate\View\View;

class KehadiranController extends Controller
{
    public function index(): View
    {
        $kehadiran = Attendance::query()
            ->with(['student:id,name,nim', 'session.course:id,name,code'])
            ->latest('created_at')
            ->paginate(50);

        return view('pages.admin.kehadiran', compact('kehadiran'));
    }

    public function export()
    {
        $kehadiran = Attendance::query()
            ->with(['student:id,name,nim', 'session.course:id,name,code'])
            ->latest('created_at')
            ->get();

        return Pdf::loadView('pages.admin.kehadiran-pdf', [
            'kehadiran' => $kehadiran,
            'generatedAt' => now(),
        ])
            ->setPaper('a4', 'landscape')
            ->download('rekap-kehadiran-'.now()->format('Ymd-His').'.pdf');
    }
}
