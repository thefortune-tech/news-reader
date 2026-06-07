import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:dio/dio.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'dart:convert';

// ─── Model ────────────────────────────────────────────────────────────────────

class Article {
  final String title;
  final String? description;
  final String url;
  final String? urlToImage;
  final String publishedAt;
  final String source;

  Article({
    this.description,
    required this.publishedAt,
    required this.source,
    required this.title,
    required this.url,
    this.urlToImage,
  });

  factory Article.fromJson(Map<String, dynamic> json) {
    return Article(
      description: json['description'],
      publishedAt: json['publishedAt'],
      source: json['source']['name'] ?? 'Unknown',
      title: json['title'],
      url: json['url'],
      urlToImage: json['urlToImage'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'description': description,
      'publishedAt': publishedAt,
      'source': {'name': source},
      'title': title,
      'url': url,
      'urlToImage': urlToImage,
    };
  }
}

// ─── Service ──────────────────────────────────────────────────────────────────

class NewsService {
  final Dio _dio = Dio();

  Future<List<Article>> getArticle() async {
    final response = await _dio.get(
      'https://newsapi.org/v2/top-headlines?country=us&apiKey=310ba2252b9646f4be79a56aafb2e01d',
    );
    return (response.data['articles'] as List)
        .map((item) => Article.fromJson(item))
        .toList();
  }
}

// ─── Riverpod Provider ────────────────────────────────────────────────────────

class NewsNotifier extends AsyncNotifier<List<Article>> {
  final _newsService = NewsService();

  @override
  Future<List<Article>> build() async {
    return await _newsService.getArticle();
  }
}

final newsProvider = AsyncNotifierProvider<NewsNotifier, List<Article>>(
  () => NewsNotifier(),
);

// ─── Bookmark Bloc ────────────────────────────────────────────────────────────

abstract class BookmarkEvent {}

class LoadBookmarks extends BookmarkEvent {}

class AddBookmark extends BookmarkEvent {
  final Article article;
  AddBookmark(this.article);
}

class RemoveBookmark extends BookmarkEvent {
  final String articleUrl;
  RemoveBookmark(this.articleUrl);
}

abstract class BookmarkState {}

class BookmarkInitial extends BookmarkState {}

class BookmarkLoaded extends BookmarkState {
  final List<Article> items;
  BookmarkLoaded(this.items);
}

class BookmarkBloc extends Bloc<BookmarkEvent, BookmarkState> {
  static const String _boxName = 'bookmarkBox';

  BookmarkBloc() : super(BookmarkInitial()) {
    on<LoadBookmarks>((event, emit) async {
      final box = await Hive.openBox(_boxName);
      final items = box.values
          .map((e) => Article.fromJson(jsonDecode(e)))
          .toList();
      emit(BookmarkLoaded(items));
    });

    on<AddBookmark>((event, emit) async {
      final box = await Hive.openBox(_boxName);
      await box.put(event.article.url, jsonEncode(event.article.toJson()));
      final items = box.values
          .map((e) => Article.fromJson(jsonDecode(e)))
          .toList();
      emit(BookmarkLoaded(items));
    });

    on<RemoveBookmark>((event, emit) async {
      final box = await Hive.openBox(_boxName);
      await box.delete(event.articleUrl);
      final items = box.values
          .map((e) => Article.fromJson(jsonDecode(e)))
          .toList();
      emit(BookmarkLoaded(items));
    });
  }
}

// ─── Main ─────────────────────────────────────────────────────────────────────

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  runApp(
    ProviderScope(
      child: BlocProvider(
        create: (_) => BookmarkBloc()..add(LoadBookmarks()),
        child: const MyApp(),
      ),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: NewsListScreen(),
    );
  }
}

// ─── News List Screen ─────────────────────────────────────────────────────────

class NewsListScreen extends ConsumerWidget {
  const NewsListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final newsState = ref.watch(newsProvider);

    return Scaffold(
      backgroundColor: const Color(0xFF0A1628),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A1628),
        title: const Text('Top Headlines',
            style: TextStyle(color: Colors.white)),
        actions: [
          IconButton(
            icon: const Icon(Icons.bookmark, color: Colors.white),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const BookmarkScreen()),
            ),
          ),
        ],
      ),
      body: newsState.when(
        loading: () => const Center(
          child: CircularProgressIndicator(color: Color(0xFF378ADD)),
        ),
        error: (e, _) => Center(
          child: Text('Error: $e',
              style: const TextStyle(color: Colors.red)),
        ),
        data: (articles) => ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: articles.length,
          itemBuilder: (context, index) {
            final article = articles[index];
            return _ArticleCard(article: article);
          },
        ),
      ),
    );
  }
}

// ─── Article Card ─────────────────────────────────────────────────────────────

class _ArticleCard extends StatelessWidget {
  final Article article;
  const _ArticleCard({required this.article});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.08),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (article.urlToImage != null)
            ClipRRect(
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(16)),
              child: Image.network(
                article.urlToImage!,
                height: 180,
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox(),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF378ADD).withOpacity(0.2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        article.source,
                        style: const TextStyle(
                          color: Color(0xFF378ADD),
                          fontSize: 11,
                        ),
                      ),
                    ),
                    const Spacer(),
                    BlocBuilder<BookmarkBloc, BookmarkState>(
                      builder: (context, state) {
                        bool isBookmarked = false;
                        if (state is BookmarkLoaded) {
                          isBookmarked = state.items
                              .any((a) => a.url == article.url);
                        }
                        return IconButton(
                          icon: Icon(
                            isBookmarked
                                ? Icons.bookmark
                                : Icons.bookmark_border,
                            color: isBookmarked
                                ? const Color(0xFF378ADD)
                                : Colors.white54,
                          ),
                          onPressed: () {
                            if (isBookmarked) {
                              context
                                  .read<BookmarkBloc>()
                                  .add(RemoveBookmark(article.url));
                            } else {
                              context
                                  .read<BookmarkBloc>()
                                  .add(AddBookmark(article));
                            }
                          },
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  article.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (article.description != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    article.description!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.5),
                      fontSize: 13,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  article.publishedAt.substring(0, 10),
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.3),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Bookmark Screen ──────────────────────────────────────────────────────────

class BookmarkScreen extends StatelessWidget {
  const BookmarkScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A1628),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A1628),
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('Bookmarks',
            style: TextStyle(color: Colors.white)),
      ),
      body: BlocBuilder<BookmarkBloc, BookmarkState>(
        builder: (context, state) {
          if (state is BookmarkLoaded && state.items.isEmpty) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('🔖', style: TextStyle(fontSize: 64)),
                  SizedBox(height: 16),
                  Text(
                    'No bookmarks yet',
                    style: TextStyle(color: Colors.white54, fontSize: 16),
                  ),
                ],
              ),
            );
          }
          if (state is BookmarkLoaded) {
            return ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: state.items.length,
              itemBuilder: (context, index) {
                return _ArticleCard(article: state.items[index]);
              },
            );
          }
          return const SizedBox();
        },
      ),
    );
  }
}