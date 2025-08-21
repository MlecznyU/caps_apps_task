import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'dart:math';
import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:bloc/bloc.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() {
  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'User Profile App',
      theme: ThemeData(primarySwatch: Colors.blue),
      home: UserProfilePage(),
      debugShowCheckedModeBanner: false,
    );
  }
}

// BLoC Events
sealed class ProductEvent {
  List<Object> get props => [];
}

class LoadProducts extends ProductEvent {}

class RefreshProducts extends ProductEvent {}

class FilterProducts extends ProductEvent {
  final String category;

  FilterProducts(this.category);

  @override
  List<Object> get props => [category];
}

class AddToCart extends ProductEvent {
  final Product product;

  AddToCart(this.product);

  @override
  List<Object> get props => [product];
}

// BLoC States
abstract class ProductState extends Equatable {
  @override
  List<Object> get props => [];
}

class ProductInitial extends ProductState {}

class ProductInitializing extends ProductState {}

class ProductLoading extends ProductState {}

class ProductChecking extends ProductState {}

class ProductLoaded extends ProductState {
  final List<Product> products;
  final List<Product> cartItems;

  ProductLoaded(this.products, this.cartItems);

  @override
  List<Object> get props => [products, cartItems];
}

class ProductError extends ProductState {
  final String message;

  ProductError(this.message);

  @override
  List<Object> get props => [message];
}

// Product model
class Product extends Equatable {
  final int id;
  final String title;
  final double price;
  final String category;
  final String description;

  Product({
    required this.id,
    required this.title,
    required this.price,
    required this.category,
    required this.description,
  });

  factory Product.fromJson(Map<String, dynamic> json) {
    return Product(
      id: json['id'],
      title: json['title'],
      price: json['price'].toDouble(),
      category: json['category'],
      description: json['description'],
    );
  }

  @override
  List<Object> get props => [id, title, price, category, description];
}

class ProductService {
  static final ProductService _instance = ProductService._internal();

  factory ProductService() => _instance;

  ProductService._internal();

  // Memory leak - Timer never cancelled
  Timer? _backgroundTimer;

  // Memory leak - StreamController never closed
  final StreamController<String> _logController = StreamController<String>();

  Stream<String> get logStream => _logController.stream;

  void startBackgroundTask() {
    _backgroundTimer = new Timer.periodic(Duration(seconds: 5), (timer) {
      _logController.add('Background task running: ${DateTime.now()}');
    });
  }

  Future<List<Product>> fetchProducts() async {
    try {
      await Future.delayed(Duration(seconds: 2));

      final response = await http.get(Uri.parse('https://fakestoreapi.com/products'));

      if (response.statusCode == 200) {
        List<dynamic> jsonList = json.decode(response.body);
        return jsonList.map((json) => Product.fromJson(json)).toList();
      } else {
        throw Exception('Failed to load products: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Network error occurred');
    }
  }

  Future<List<Product>> fetchProductsByCategory(String category) async {
    for (int i = 0; i < 100000; i++) {
      math.sqrt(i.toDouble());
    }

    final allProducts = await fetchProducts();
    return allProducts.where((product) => product.category.toLowerCase().contains(category.toLowerCase())).toList();
  }
}

class ProductBloc extends Bloc<ProductEvent, ProductState> {
  final ProductService productService;

  StreamSubscription? _logSubscription;

  Timer? _refreshTimer;

  ProductBloc(this.productService) : super(ProductInitial()) {
    _logSubscription = productService.logStream.listen((log) {
      print('Service log: $log');
    });

    _refreshTimer = Timer.periodic(Duration(seconds: 30), (timer) {
      add(RefreshProducts());
    });

    on<LoadProducts>(_onLoadProducts);
    on<RefreshProducts>(_onRefreshProducts);
    on<FilterProducts>(_onFilterProducts);
    on<AddToCart>(_onAddToCart);
  }

  Future<void> _onLoadProducts(LoadProducts event, Emitter<ProductState> emit) async {
    emit(ProductLoading());
    try {
      final products = await productService.fetchProducts();
      emit(ProductLoaded(products, []));
    } catch (e) {
      emit(ProductError(e.toString()));
    }
  }

  Future<void> _onRefreshProducts(RefreshProducts event, Emitter<ProductState> emit) async {
    try {
      final products = await productService.fetchProducts();
      final currentState = state;
      List<Product> cartItems = [];
      if (currentState is ProductLoaded) {
        cartItems = currentState.cartItems;
      }
      emit(ProductLoaded(products, cartItems));
    } catch (e) {
      emit(ProductError(e.toString()));
    }
  }

  Future<void> _onFilterProducts(FilterProducts event, Emitter<ProductState> emit) async {
    emit(ProductLoading());
    try {
      final products = await productService.fetchProductsByCategory(event.category);
      final currentState = state;
      List<Product> cartItems = [];
      if (currentState is ProductLoaded) {
        cartItems = currentState.cartItems;
      }
      emit(ProductLoaded(products, cartItems));
    } catch (e) {
      emit(ProductError(e.toString()));
    }
  }

  void _onAddToCart(AddToCart event, Emitter<ProductState> emit) {
    final currentState = state;
    if (currentState is ProductLoaded) {
      final updatedCart = List<Product>.from(currentState.cartItems)..add(event.product);
      emit(ProductLoaded(currentState.products, updatedCart));
    }
  }

  // Missing close method - memory leaks
  // @override
  // Future<void> close() {
  //   _logSubscription?.cancel();
  //   _refreshTimer?.cancel();
  //   return super.close();
  // }
}

// Product page with BLoC and additional issues
class ProductPage extends StatefulWidget {
  @override
  _ProductPageState createState() => _ProductPageState();
}

class _ProductPageState extends State<ProductPage> {
  late ProductBloc _productBloc;
  late ProductService _productService;

  Timer? _uiUpdateTimer;
  Timer? _analyticsTimer;

  TextEditingController searchController = TextEditingController();
  ScrollController scrollController = ScrollController();

  String selectedCategory = 'all';

  @override
  void initState() {
    super.initState();

    _productService = ProductService();
    _productService.startBackgroundTask();

    _productBloc = ProductBloc(_productService);
    _productBloc.add(LoadProducts());

    _uiUpdateTimer = Timer.periodic(Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(() {
        });
      }
    });

    _analyticsTimer = Timer.periodic(Duration(seconds: 10), (timer) {
      print('Analytics: User still on products page');
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Products'),
        actions: [
          new IconButton(
            icon: Icon(Icons.shopping_cart),
            onPressed: () async {
              await Future.delayed(Duration(milliseconds: 500));
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Cart opened')));
            },
          ),
        ],
      ),
      body: BlocProvider(
        create: (context) => _productBloc,
        child: Column(
          children: [
            new Padding(
              padding: EdgeInsets.all(16.0),
              child: Column(
                children: [
                  TextField(
                    controller: searchController,
                    decoration: InputDecoration(
                      labelText: 'Search products',
                      border: OutlineInputBorder(),
                      suffixIcon: IconButton(
                        icon: Icon(Icons.search),
                        onPressed: () async {
                          // Async operation using context without mounted check
                          await Future.delayed(Duration(milliseconds: 200));
                          FocusScope.of(context).unfocus();
                        },
                      ),
                    ),
                  ),
                  SizedBox(height: 16),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        buildCategoryChip('all', 'All'),
                        buildCategoryChip('electronics', 'Electronics'),
                        buildCategoryChip('jewelery', 'Jewelry'),
                        buildCategoryChip('men\'s clothing', 'Men\'s'),
                        buildCategoryChip('women\'s clothing', 'Women\'s'),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            Expanded(
              child: BlocBuilder<ProductBloc, ProductState>(
                builder: (context, state) {
                  if (state is ProductInitial || state is ProductLoading) {
                    return Center(child: CircularProgressIndicator());
                  } else if (state is ProductLoaded) {
                    return buildProductList(state.products);
                  } else if (state is ProductError) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.error, size: 64, color: Colors.red),
                          SizedBox(height: 16),
                          Text(state.message),
                          ElevatedButton(onPressed: () => _productBloc.add(LoadProducts()), child: Text('Retry')),
                        ],
                      ),
                    );
                  }
                  return Container();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget buildCategoryChip(String category, String label) {
    return new Padding(
      padding: EdgeInsets.only(right: 8.0),
      child: FilterChip(
        label: Text(label),
        selected: selectedCategory == category,
        onSelected: (selected) {
          setState(() {
            selectedCategory = category;
          });
          if (category == 'all') {
            _productBloc.add(LoadProducts());
          } else {
            _productBloc.add(FilterProducts(category));
          }
        },
      ),
    );
  }

  Widget buildProductList(List<Product> products) {
    return ListView.builder(
      controller: scrollController,
      itemCount: products.length,
      itemBuilder: (context, index) {
        final product = products[index];
        // Missing key for ListTile
        return Card(
          margin: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: ListTile(
            title: Text(product.title),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('\$${product.price.toStringAsFixed(2)}'),
                Text(product.description, maxLines: 2, overflow: TextOverflow.ellipsis),
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: Icon(Icons.favorite_border),
                  onPressed: () async {
                    await Future.delayed(Duration(milliseconds: 300));
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Added to favorites')));
                  },
                ),
                IconButton(
                  icon: new Icon(Icons.add_shopping_cart),
                  onPressed: () {
                    _productBloc.add(AddToCart(product));
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // @override
  // void dispose() {
  //   _uiUpdateTimer?.cancel();
  //   _analyticsTimer?.cancel();
  //   searchController.dispose();
  //   scrollController.dispose();
  //   _productBloc.close();
  //   super.dispose();
  // }
}

class UserProfilePage extends StatefulWidget {
  @override
  _UserProfilePageState createState() => _UserProfilePageState();
}

class _UserProfilePageState extends State<UserProfilePage> {
  TextEditingController nameController = TextEditingController();
  TextEditingController emailController = TextEditingController();
  List<String> users = [];
  List<String> largeDataList = [];
  bool isLoading = false;
  String userData = '';

  Timer? _statusTimer;
  StreamController<String>? _userStreamController;

  @override
  void initState() {
    super.initState();
    generateLargeDataset();

    _userStreamController = new StreamController<String>();

    _statusTimer = new Timer.periodic(Duration(seconds: 5), (timer) {
      _userStreamController?.add('Status update: ${DateTime.now()}');
    });
  }

  void generateLargeDataset() {
    largeDataList = List.generate(5000, (index) => 'Item ${index + 1} - ${Random().nextInt(10000)}');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('User Profile Manager'),
        backgroundColor: Color(0xFF2196F3),
        actions: [
          IconButton(
            icon: Icon(Icons.shopping_bag),
            onPressed: () {
              Navigator.push(context, MaterialPageRoute(builder: (context) => ProductPage()));
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.grey.withOpacity(0.5),
                      spreadRadius: 2,
                      blurRadius: 5,
                      offset: Offset(0, 3),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    TextField(
                      controller: nameController,
                      decoration: InputDecoration(labelText: 'Name', border: OutlineInputBorder()),
                    ),
                    SizedBox(height: 16),
                    TextField(
                      controller: emailController,
                      decoration: InputDecoration(labelText: 'Email', border: OutlineInputBorder()),
                    ),
                    SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () {
                              addUser();
                            },
                            child: Text('Add User'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.green,
                              foregroundColor: Colors.white,
                              padding: EdgeInsets.symmetric(vertical: 15),
                            ),
                          ),
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () async {
                              setState(() {
                                isLoading = true;
                              });
                              await fetchUserData();
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Data fetched successfully!'), backgroundColor: Colors.blue),
                              );
                              setState(() {
                                isLoading = false;
                              });
                            },
                            child: isLoading
                                ? SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                    ),
                                  )
                                : Text('Fetch Data'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.blue,
                              foregroundColor: Colors.white,
                              padding: EdgeInsets.symmetric(vertical: 15),
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(width: 10),
                    ElevatedButton(
                      onPressed: () async {
                        await performSlowOperation();
                        showDialog(
                          context: context,
                          builder: (BuildContext context) {
                            return AlertDialog(
                              title: Text('Operation Complete'),
                              content: Text('The slow operation has finished.'),
                              actions: [
                                TextButton(
                                  child: Text('OK'),
                                  onPressed: () {
                                    Navigator.of(context).pop();
                                  },
                                ),
                              ],
                            );
                          },
                        );
                      },
                      child: Text('Slow Operation'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.orange,
                        foregroundColor: Colors.white,
                        padding: EdgeInsets.symmetric(vertical: 15),
                      ),
                    ),
                  ],
                ),
              ),

              SizedBox(height: 20),
              Container(
                height: 200,
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  children: [
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.grey[200],
                        borderRadius: BorderRadius.only(topLeft: Radius.circular(8), topRight: Radius.circular(8)),
                      ),
                      child: Text(
                        'Added Users (${users.length})',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                    ),
                    Expanded(
                      child: users.isEmpty
                          ? Center(
                              child: Text('No users added yet', style: TextStyle(color: Colors.grey[600])),
                            )
                          : ListView.builder(
                              itemCount: users.length,
                              itemBuilder: (context, index) {
                                return ListTile(
                                  title: Text(users[index]),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: Icon(Icons.edit, color: Colors.blue),
                                        onPressed: () {
                                          editUser(index);
                                        },
                                      ),
                                      IconButton(
                                        icon: Icon(Icons.delete, color: Colors.red),
                                        onPressed: () {
                                          setState(() {
                                            users.removeAt(index);
                                          });
                                        },
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),

              SizedBox(height: 20),
              Container(
                height: 300,
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  children: [
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.red[200],
                        borderRadius: BorderRadius.only(topLeft: Radius.circular(8), topRight: Radius.circular(8)),
                      ),
                      child: Text(
                        'Large Dataset (${largeDataList.length} items)',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          children: largeDataList.map((item) {
                            return Container(
                              padding: EdgeInsets.all(8),
                              margin: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.grey[100],
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.circle, size: 8, color: Colors.blue),
                                  SizedBox(width: 8),
                                  Expanded(child: Text(item, style: TextStyle(fontSize: 12))),
                                  // Action buttons without keys
                                  IconButton(
                                    iconSize: 16,
                                    icon: Icon(Icons.star_border),
                                    onPressed: () {
                                      // Some action
                                    },
                                  ),
                                  IconButton(
                                    iconSize: 16,
                                    icon: Icon(Icons.more_vert),
                                    onPressed: () {
                                      // Some action
                                    },
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              SizedBox(height: 20),

              if (userData.isNotEmpty)
                Container(
                  padding: EdgeInsets.all(15),
                  decoration: BoxDecoration(
                    color: Colors.grey[100],
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.grey[300]!),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Fetched User Data:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: Colors.grey[300]!),
                        ),
                        child: Text(userData, style: TextStyle(fontFamily: 'Courier', fontSize: 12)),
                      ),
                    ],
                  ),
                ),

              SizedBox(height: 40),

              buildStatisticsWidget(),

              SizedBox(height: 20),
              Container(
                height: 200,
                child: Column(
                  children: [
                    Text('Animated Items (Tap to remove)', style: TextStyle(fontWeight: FontWeight.bold)),
                    SizedBox(height: 10),
                    Expanded(child: ListView(children: buildAnimatedItems())),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> buildAnimatedItems() {
    return List.generate(8, (index) {
      return AnimatedContainer(
        duration: Duration(milliseconds: 300),
        margin: EdgeInsets.symmetric(vertical: 2),
        padding: EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.primaries[index % Colors.primaries.length].shade100,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(Icons.star, color: Colors.primaries[index % Colors.primaries.length]),
            SizedBox(width: 10),
            Expanded(child: Text('Animated Item ${index + 1}')),
            GestureDetector(
              onTap: () {
                setState(() {
                });
              },
              child: Icon(Icons.close, color: Colors.red),
            ),
          ],
        ),
      );
    });
  }

  void editUser(int index) async {
    await Future.delayed(Duration(seconds: 2));

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text('Edit User'),
          content: Text('Edit functionality for: ${users[index]}'),
          actions: [
            TextButton(
              child: Text('Cancel'),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
            TextButton(
              child: Text('Save'),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    );
  }

  Future<void> performSlowOperation() async {
    await Future.delayed(Duration(seconds: 3));

    for (int i = 0; i < 10000; i++) {
      math.sqrt(i.toDouble());
    }
  }

  void addUser() async {
    String name = nameController.text.trim();
    String email = emailController.text.trim();

    await Future.delayed(Duration(seconds: 1));

    if (name.isNotEmpty && email.isNotEmpty) {
      String userInfo = '$name ($email)';
      setState(() {
        users.add(userInfo);
      });
      nameController.clear();
      emailController.clear();

      // Show success message
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('User added successfully!'),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 2),
        ),
      );
    } else {
      // Show error message
      showDialog(
        context: context,
        builder: (BuildContext context) {
          return AlertDialog(
            title: Text('Error'),
            content: Text('Please fill in both name and email fields.'),
            actions: [
              TextButton(
                child: Text('OK'),
                onPressed: () {
                  Navigator.of(context).pop();
                },
              ),
            ],
          );
        },
      );
    }
  }

  Future<void> fetchUserData() async {
    try {
      final response = await http.get(
        Uri.parse('https://jsonplaceholder.typicode.com/users/1'),
        headers: {'Content-Type': 'application/json'},
      );

      if (response.statusCode == 200) {
        Map<String, dynamic> jsonData = json.decode(response.body);
        setState(() {
          userData = json.encode(jsonData);
        });
      } else {
        setState(() {
          userData = 'Error: Failed to fetch data (${response.statusCode})';
        });
      }
    } catch (e) {
      setState(() {
        userData = 'Error: $e';
      });
    }
  }

  Widget buildStatisticsWidget() {
    return Container(
      key: GlobalKey(),
      padding: EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.purple[100]!, Colors.purple[50]!],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            'App Statistics',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.purple[800]),
          ),
          SizedBox(height: 15),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              buildStatCard('Total Users', users.length.toString(), Icons.people),
              buildStatCard('API Calls', userData.isEmpty ? '0' : '1', Icons.api),
              buildStatCard('Large Items', largeDataList.length.toString(), Icons.list),
              buildStatCard(
                'Active Session',
                '${DateTime.now().hour}:${DateTime.now().minute.toString().padLeft(2, '0')}',
                Icons.schedule,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget buildStatCard(String title, String value, IconData icon) {
    return Container(
      padding: EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 4, offset: Offset(0, 2))],
      ),
      child: Column(
        children: [
          Icon(icon, color: Colors.purple[600], size: 20),
          SizedBox(height: 5),
          Text(
            value,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.purple[800]),
          ),
          Text(title, style: TextStyle(fontSize: 8, color: Colors.grey[600])),
        ],
      ),
    );
  }

  @override
  void dispose() {
    nameController.dispose();
    emailController.dispose();
    _statusTimer?.cancel();
    _userStreamController?.close();
  }
}
