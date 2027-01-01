import 'package:flutter/material.dart';

import '../core/local_store.dart';
import '../core/tekan.dart';
import 'nordix_pages.dart';

/// Satu pintasan: nama yang tampil dan perintah shell yang dijalankan.
class Favorit {
  const Favorit(this.nama, this.perintah);
  final String nama, perintah;
}

const _bawaan = [
  Favorit('Perbarui daftar paket', 'apk update'),
  Favorit('Ruang disk', 'df -h'),
  Favorit('Memori', 'free -m'),
  Favorit('Alamat IP', 'ip addr'),
];

const _kunci = 'nordix.favorit';

/// Daftar perintah favorit di Beranda. Ketuk = jalankan, pensil = ubah/hapus.
class FavoritSection extends StatefulWidget {
  const FavoritSection({super.key, required this.onRun});
  final ValueChanged<String> onRun;

  @override
  State<FavoritSection> createState() => _FavoritState();
}

class _FavoritState extends State<FavoritSection> {
  List<Favorit>? _list;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final raw = await LocalStore.readList(_kunci);
    if (!mounted) return;
    setState(() => _list = raw == null ? [..._bawaan] : [for (final m in raw) Favorit('${m['nama']}', '${m['perintah']}')]);
  }

  /// [i] null = tambah baru.
  Future<void> _edit(int? i) async {
    final list = _list;
    if (list == null) return;
    final hasil = await showDialog<({Favorit? isi})>(
      context: context,
      builder: (_) => _FavoritDialog(awal: i == null ? null : list[i]),
    );
    if (hasil == null || !mounted) return;
    final baru = [...list];
    final isi = hasil.isi;
    if (isi == null) {
      if (i != null) baru.removeAt(i);
    } else if (i == null) {
      baru.add(isi);
    } else {
      baru[i] = isi;
    }
    setState(() => _list = baru);
    await LocalStore.writeList(_kunci, [
      for (final f in baru) {'nama': f.nama, 'perintah': f.perintah},
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final list = _list ?? const <Favorit>[];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        const Expanded(child: Text('Perintah favorit', style: TextStyle(fontSize: 18, fontWeight: w8, color: kInk))),
        Tekan(
          onTap: () => _edit(null),
          decoration: kartu(18),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.add, size: 18, color: kBlue),
              SizedBox(width: 4),
              Text('Tambah', style: TextStyle(fontSize: 13, fontWeight: w8, color: kBlue)),
            ]),
          ),
        ),
      ]),
      const SizedBox(height: 10),
      if (_list != null && list.isEmpty)
        const Text('Belum ada pintasan. Ketuk Tambah untuk menyimpan perintah.',
            style: TextStyle(fontSize: 14, color: kSub)),
      for (final (i, f) in list.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Container(
            decoration: kartu(18),
            child: Row(children: [
              Expanded(
                child: Tekan(
                  onTap: () => widget.onRun(f.perintah),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                    child: Row(children: [
                      const Icon(Icons.play_arrow_rounded, size: 26, color: kBlue),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(f.nama,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 15, fontWeight: w8, color: kInk)),
                          Text(f.perintah,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13, fontFamily: 'monospace', color: kSub)),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ),
              Tekan(
                label: 'Ubah ${f.nama}',
                radius: 24,
                onTap: () => _edit(i),
                child: const SizedBox(width: 48, height: 48, child: Icon(Icons.edit_outlined, size: 20, color: kGrey)),
              ),
              const SizedBox(width: 4),
            ]),
          ),
        ),
    ]);
  }
}

/// Hasil: null = batal, (isi: null) = hapus, (isi: ...) = simpan.
class _FavoritDialog extends StatefulWidget {
  const _FavoritDialog({this.awal});
  final Favorit? awal;

  @override
  State<_FavoritDialog> createState() => _FavoritDialogState();
}

class _FavoritDialogState extends State<_FavoritDialog> {
  late final _nama = TextEditingController(text: widget.awal?.nama ?? '');
  late final _perintah = TextEditingController(text: widget.awal?.perintah ?? '');
  String? _galat;

  @override
  void dispose() {
    _nama.dispose();
    _perintah.dispose();
    super.dispose();
  }

  void _simpan() {
    final perintah = _perintah.text.trim();
    if (perintah.isEmpty) {
      setState(() => _galat = 'Isi perintahnya dulu');
      return;
    }
    final nama = _nama.text.trim();
    Navigator.pop(context, (isi: Favorit(nama.isEmpty ? perintah : nama, perintah)));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: Text(widget.awal == null ? 'Tambah pintasan' : 'Ubah pintasan'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: _perintah,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.visiblePassword,
            decoration: InputDecoration(labelText: 'Perintah', hintText: 'contoh: apk upgrade', errorText: _galat),
            onSubmitted: (_) => _simpan(),
          ),
          TextField(
            controller: _nama,
            decoration: const InputDecoration(labelText: 'Nama (boleh kosong)'),
            onSubmitted: (_) => _simpan(),
          ),
        ]),
        actions: [
          if (widget.awal != null)
            TextButton(onPressed: () => Navigator.pop(context, (isi: null)), child: const Text('Hapus')),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
          FilledButton(onPressed: _simpan, child: const Text('Simpan')),
        ],
      );
}
