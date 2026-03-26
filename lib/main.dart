import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:webview_flutter/webview_flutter.dart';

late List<CameraDescription> cameras;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  cameras = await availableCameras();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Centro Multimedia',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFE56B1F),
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFFFF4E9),
        useMaterial3: true,
      ),
      home: const MultimediaHomePage(),
    );
  }
}

enum HomeSection {
  camera,
  multimedia,
  browser,
}

enum CaptureType {
  photo,
  video,
}

class CapturedMedia {
  const CapturedMedia({
    required this.path,
    required this.type,
    required this.createdAt,
  });

  final String path;
  final CaptureType type;
  final DateTime createdAt;
}

class MultimediaHomePage extends StatefulWidget {
  const MultimediaHomePage({super.key});

  @override
  State<MultimediaHomePage> createState() => _MultimediaHomePageState();
}

class _MultimediaHomePageState extends State<MultimediaHomePage> {
  static const String _genshinTrailerHtml = '''
<!DOCTYPE html>
<html>
  <head>
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <style>
      html, body {
        margin: 0;
        padding: 0;
        height: 100%;
        background: #000;
        overflow: hidden;
      }
      #player {
        width: 100%;
        height: 100%;
      }
    </style>
  </head>
  <body>
    <div id="player"></div>
    <script src="https://www.youtube.com/iframe_api"></script>
    <script>
      let player;

      function onYouTubeIframeAPIReady() {
        player = new YT.Player('player', {
          videoId: 'TAlKhARUcoY',
          playerVars: {
            autoplay: 0,
            controls: 1,
            rel: 0
          }
        });
      }

      function playVideo() {
        if (player) {
          player.playVideo();
        }
      }

      function pauseVideo() {
        if (player) {
          player.pauseVideo();
        }
      }
    </script>
  </body>
</html>
''';

  CameraController? _cameraController;
  Future<void>? _cameraFuture;
  final AudioPlayer _audioPlayer = AudioPlayer();
  VideoPlayerController? _capturedVideoController;
  final List<CapturedMedia> _capturedItems = [];
  final List<_BrowserDestination> _browserDestinations = const [
    _BrowserDestination(label: 'Flutter', icon: Icons.flutter_dash, url: 'https://flutter.dev'),
    _BrowserDestination(label: 'Genshin', icon: Icons.public, url: 'https://genshin.hoyoverse.com'),
    _BrowserDestination(label: 'Google', icon: Icons.travel_explore, url: 'https://www.google.com'),
  ];

  late final WebViewController _webViewController;
  late final WebViewController _sampleVideoWebViewController;
  HomeSection _selectedSection = HomeSection.multimedia;
  CapturedMedia? _selectedMedia;
  int _browserIndex = 0;
  bool _isRecording = false;
  bool _isAudioPlaying = false;
  bool _isSampleVideoPlaying = false;
  bool _isAudioReady = false;

  @override
  void initState() {
    super.initState();
    _initCamera();
    _initAudio();
    _initSampleVideo();
    _initWebView();
  }

  void _initCamera() {
    if (cameras.isEmpty) {
      return;
    }

    _cameraController = CameraController(
      cameras.first,
      ResolutionPreset.medium,
      enableAudio: true,
    );
    _cameraFuture = _cameraController!.initialize();
  }

  void _initAudio() {
    _configureAudioPlayer();

    _audioPlayer.onPlayerStateChanged.listen((state) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isAudioPlaying = state == PlayerState.playing;
      });
    });

    _audioPlayer.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() {
          _isAudioPlaying = false;
        });
      }
    });
  }

  Future<void> _configureAudioPlayer() async {
    await _audioPlayer.setPlayerMode(PlayerMode.mediaPlayer);
    await _audioPlayer.setReleaseMode(ReleaseMode.release);
    await _audioPlayer.setVolume(1.0);
    await _audioPlayer.setSource(AssetSource('genshin/media/audio/genshin_inazuma.mp3'));

    if (!mounted) {
      return;
    }

    setState(() {
      _isAudioReady = true;
    });
  }

  void _initSampleVideo() {
    _sampleVideoWebViewController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..loadHtmlString(_genshinTrailerHtml);
  }

  void _initWebView() {
    _webViewController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..loadRequest(Uri.parse(_browserDestinations[_browserIndex].url));
  }

  @override
  void dispose() {
    _cameraController?.dispose();
    _audioPlayer.dispose();
    _capturedVideoController?.dispose();
    super.dispose();
  }

  Future<void> _takePhoto() async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) {
      return;
    }

    final file = await controller.takePicture();
    final media = CapturedMedia(
      path: file.path,
      type: CaptureType.photo,
      createdAt: DateTime.now(),
    );

    setState(() {
      _capturedItems.insert(0, media);
      _selectedMedia = media;
      _selectedSection = HomeSection.multimedia;
    });
  }

  Future<void> _toggleVideoRecording() async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) {
      return;
    }

    if (_isRecording) {
      final file = await controller.stopVideoRecording();
      final media = CapturedMedia(
        path: file.path,
        type: CaptureType.video,
        createdAt: DateTime.now(),
      );

      setState(() {
        _isRecording = false;
        _capturedItems.insert(0, media);
        _selectedMedia = media;
        _selectedSection = HomeSection.multimedia;
      });

      await _loadCapturedVideo(media.path);
      return;
    }

    await controller.prepareForVideoRecording();
    await controller.startVideoRecording();
    setState(() {
      _isRecording = true;
    });
  }

  Future<void> _loadCapturedVideo(String path) async {
    await _capturedVideoController?.dispose();

    final controller = VideoPlayerController.file(File(path));
    await controller.initialize();
    await controller.setLooping(true);

    if (!mounted) {
      await controller.dispose();
      return;
    }

    setState(() {
      _capturedVideoController = controller;
    });
  }

  Future<void> _selectMedia(CapturedMedia media) async {
    if (media.type == CaptureType.video) {
      await _loadCapturedVideo(media.path);
    }

    setState(() {
      _selectedMedia = media;
      _selectedSection = HomeSection.multimedia;
    });
  }

  Future<void> _toggleSampleAudio() async {
    if (_isAudioPlaying) {
      await _audioPlayer.pause();
      setState(() {
        _isAudioPlaying = false;
      });
      return;
    }

    if (!_isAudioReady) {
      await _configureAudioPlayer();
    }

    await _audioPlayer.resume();
  }

  Future<void> _toggleSampleVideo() async {
    if (_isSampleVideoPlaying) {
      await _sampleVideoWebViewController.runJavaScript('pauseVideo();');
    } else {
      await _sampleVideoWebViewController.runJavaScript('playVideo();');
    }

    setState(() {
      _isSampleVideoPlaying = !_isSampleVideoPlaying;
    });
  }

  void _changeBrowserTab(int index) {
    setState(() {
      _browserIndex = index;
      _selectedSection = HomeSection.browser;
    });
    _webViewController.loadRequest(Uri.parse(_browserDestinations[index].url));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Centro Multimedia'),
        backgroundColor: const Color(0xFFE56B1F),
        foregroundColor: Colors.white,
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 900;

          if (isWide) {
            return Row(
              children: [
                Expanded(child: _buildSectionCard(_buildCameraPanel())),
                Expanded(flex: 2, child: _buildSectionCard(_buildMultimediaPanel())),
                Expanded(child: _buildSectionCard(_buildBrowserPanel())),
              ],
            );
          }

          return _buildMobileSection();
        },
      ),
      bottomNavigationBar: BottomAppBar(
        color: const Color(0xFFF6D7BE),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _BottomActionButton(
                icon: Icons.camera_alt,
                label: 'Camara',
                isSelected: _selectedSection == HomeSection.camera,
                onTap: () => setState(() => _selectedSection = HomeSection.camera),
              ),
              _BottomActionButton(
                icon: Icons.play_circle_fill,
                label: 'Multimedia',
                isSelected: _selectedSection == HomeSection.multimedia,
                onTap: () => setState(() => _selectedSection = HomeSection.multimedia),
              ),
              _BottomActionButton(
                icon: Icons.language,
                label: 'Navegador',
                isSelected: _selectedSection == HomeSection.browser,
                onTap: () => setState(() => _selectedSection = HomeSection.browser),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMobileSection() {
    switch (_selectedSection) {
      case HomeSection.camera:
        return _buildSectionCard(_buildCameraPanel());
      case HomeSection.multimedia:
        return _buildSectionCard(_buildMultimediaPanel());
      case HomeSection.browser:
        return _buildSectionCard(_buildBrowserPanel());
    }
  }

  Widget _buildSectionCard(Widget child) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Card(
        elevation: 3,
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: child,
        ),
      ),
    );
  }

  Widget _buildCameraPanel() {
    final controller = _cameraController;
    if (controller == null || _cameraFuture == null) {
      return const Center(
        child: Text('No se encontro ninguna camara en este dispositivo.'),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Camara',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: FutureBuilder<void>(
            future: _cameraFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }

              return ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: CameraPreview(controller),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        Text(
          _isRecording
              ? 'Grabando video. Pulsa el boton rojo para detener.'
              : 'Toma foto o graba video. Todo aparecera en Multimedia.',
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _takePhoto,
                icon: const Icon(Icons.photo_camera),
                label: const Text('Tomar foto'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _isRecording ? Colors.red : null,
                  foregroundColor: _isRecording ? Colors.white : null,
                ),
                onPressed: _toggleVideoRecording,
                icon: Icon(_isRecording ? Icons.stop_circle : Icons.videocam),
                label: Text(_isRecording ? 'Detener' : 'Grabar video'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMultimediaPanel() {
    final capturedController = _capturedVideoController;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Multimedia',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          'Aqui puedes reproducir audio y video de Genshin Impact, y abrir lo que capturaste en la camara.',
        ),
        const SizedBox(height: 16),
        Expanded(
          child: ListView(
            children: [
              _PanelBox(
                title: 'Video de Genshin Impact',
                child: Column(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: SizedBox(
                        height: 220,
                        width: double.infinity,
                        child: WebViewWidget(controller: _sampleVideoWebViewController),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: _toggleSampleVideo,
                      icon: Icon(
                        _isSampleVideoPlaying ? Icons.pause : Icons.play_arrow,
                      ),
                      label: Text(
                        _isSampleVideoPlaying ? 'Pausar video' : 'Reproducir video',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _PanelBox(
                title: 'Audio de Genshin Impact',
                child: ElevatedButton.icon(
                  onPressed: _toggleSampleAudio,
                  icon: Icon(_isAudioPlaying ? Icons.pause : Icons.play_arrow),
                  label: Text(_isAudioPlaying ? 'Pausar audio' : 'Reproducir audio'),
                ),
              ),
              const SizedBox(height: 16),
              _PanelBox(
                title: 'Contenido de la camara',
                child: _selectedMedia == null
                    ? const Text('Todavia no has tomado fotos ni grabado videos.')
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _selectedMedia!.type == CaptureType.photo
                                ? 'Foto seleccionada'
                                : 'Video seleccionado',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 12),
                          if (_selectedMedia!.type == CaptureType.photo)
                            ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: Image.file(
                                File(_selectedMedia!.path),
                                height: 220,
                                width: double.infinity,
                                fit: BoxFit.cover,
                              ),
                            )
                          else if (capturedController != null && capturedController.value.isInitialized)
                            Column(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(16),
                                  child: AspectRatio(
                                    aspectRatio: capturedController.value.aspectRatio,
                                    child: VideoPlayer(capturedController),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                ElevatedButton.icon(
                                  onPressed: () {
                                    setState(() {
                                      if (capturedController.value.isPlaying) {
                                        capturedController.pause();
                                      } else {
                                        capturedController.play();
                                      }
                                    });
                                  },
                                  icon: Icon(
                                    capturedController.value.isPlaying
                                        ? Icons.pause_circle
                                        : Icons.play_circle,
                                  ),
                                  label: Text(
                                    capturedController.value.isPlaying ? 'Pausar captura' : 'Reproducir captura',
                                  ),
                                ),
                              ],
                            )
                          else
                            const Center(child: CircularProgressIndicator()),
                        ],
                      ),
              ),
              const SizedBox(height: 16),
              _PanelBox(
                title: 'Historial',
                child: _capturedItems.isEmpty
                    ? const Text('Tus fotos y videos apareceran aqui.')
                    : Column(
                        children: _capturedItems.map((item) {
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              item.type == CaptureType.photo ? Icons.image : Icons.movie,
                            ),
                            title: Text(
                              item.type == CaptureType.photo ? 'Foto capturada' : 'Video grabado',
                            ),
                            subtitle: Text(item.createdAt.toLocal().toString()),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => _selectMedia(item),
                          );
                        }).toList(),
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBrowserPanel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Navegador',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text('Usa la barra inferior de este panel para cambiar de pagina.'),
        const SizedBox(height: 12),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: WebViewWidget(controller: _webViewController),
          ),
        ),
        const SizedBox(height: 12),
        NavigationBar(
          selectedIndex: _browserIndex,
          onDestinationSelected: _changeBrowserTab,
          destinations: _browserDestinations
              .map(
                (item) => NavigationDestination(
                  icon: Icon(item.icon),
                  label: item.label,
                ),
              )
              .toList(),
        ),
      ],
    );
  }
}

class _PanelBox extends StatelessWidget {
  const _PanelBox({
    required this.title,
    required this.child,
  });

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8F1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFF2C7A0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _BottomActionButton extends StatelessWidget {
  const _BottomActionButton({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = isSelected ? const Color(0xFFE56B1F) : const Color(0xFF7B5D48);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 30),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BrowserDestination {
  const _BrowserDestination({
    required this.label,
    required this.icon,
    required this.url,
  });

  final String label;
  final IconData icon;
  final String url;
}
