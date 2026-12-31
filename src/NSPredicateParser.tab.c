/* A Bison parser, made by GNU Bison 3.8.2.  */

/* Bison implementation for Yacc-like parsers in C

   Copyright (C) 1984, 1989-1990, 2000-2015, 2018-2021 Free Software Foundation,
   Inc.

   This program is free software: you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation, either version 3 of the License, or
   (at your option) any later version.

   This program is distributed in the hope that it will be useful,
   but WITHOUT ANY WARRANTY; without even the implied warranty of
   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
   GNU General Public License for more details.

   You should have received a copy of the GNU General Public License
   along with this program.  If not, see <https://www.gnu.org/licenses/>.  */

/* As a special exception, you may create a larger work that contains
   part or all of the Bison parser skeleton and distribute that work
   under terms of your choice, so long as that work isn't itself a
   parser generator using the skeleton or a modified version thereof
   as a parser skeleton.  Alternatively, if you modify or redistribute
   the parser skeleton itself, you may (at your option) remove this
   special exception, which will cause the skeleton and the resulting
   Bison output files to be licensed under the GNU General Public
   License without this special exception.

   This special exception was added by the Free Software Foundation in
   version 2.2 of Bison.  */

/* C LALR(1) parser skeleton written by Richard Stallman, by
   simplifying the original so-called "semantic" parser.  */

/* DO NOT RELY ON FEATURES THAT ARE NOT DOCUMENTED in the manual,
   especially those whose name start with YY_ or yy_.  They are
   private implementation details that can be changed or removed.  */

/* All symbols defined below should begin with yy or YY, to avoid
   infringing on user name space.  This should be done even for local
   variables, as they might otherwise be expanded by user macros.
   There are some unavoidable exceptions within include files to
   define necessary library symbols; they are noted "INFRINGES ON
   USER NAME SPACE" below.  */

/* Identify Bison output, and Bison version.  */
#define YYBISON 30802

/* Bison version string.  */
#define YYBISON_VERSION "3.8.2"

/* Skeleton name.  */
#define YYSKELETON_NAME "yacc.c"

/* Pure parsers.  */
#define YYPURE 1

/* Push parsers.  */
#define YYPUSH 0

/* Pull parsers.  */
#define YYPULL 1


/* Substitute the variable and function names.  */
#define yyparse         predicate_parse
#define yylex           predicate_lex
#define yyerror         predicate_error
#define yydebug         predicate_debug
#define yynerrs         predicate_nerrs

/* First part of user prologue.  */
#line 1 "NSPredicateParser.ym"

    #import <Foundation/NSPredicate.h>
    #import <Foundation/NSCompoundPredicate.h>
    #import <Foundation/NSComparisonPredicate.h>
    #import <Foundation/NSDate.h>
    #import <Foundation/NSExpression.h>
    #import <Foundation/NSNull.h>
    #import "NSPredicateInternal.h"
    #import "NSPredicateOperator.h"
    #import "NSExpressionInternal.h"

    #import "NSPredicateParser.tab.h"
    #import "NSPredicateLexer.h"

#if !__BLOCKS__
#define args(formatType) ((args)->function((args)->context, (formatType)))
#endif

    CF_PRIVATE int predicate_parse(yyscan_t lexer, argBlock args, NSPredicate **predicate);

    extern void _predicate_lexer_create(const char *string, yyscan_t *lexer, YY_BUFFER_STATE *state);
    extern void _predicate_lexer_destroy(yyscan_t lexer, YY_BUFFER_STATE state);

    static void predicate_error(yyscan_t scanner, argBlock args, NSPredicate **predicate, const char *error);

    static NSTruePredicate *truePredicate;
    static NSFalsePredicate *falsePredicate;

    static NSConstantValueExpression *zeroExpression;
    static NSConstantValueExpression *nullExpression;
    static NSConstantValueExpression *yesExpression;
    static NSConstantValueExpression *noExpression;

    static NSSymbolicExpression *firstExpression;
    static NSSymbolicExpression *lastExpression;
    static NSSymbolicExpression *sizeExpression;

    static NSSelfExpression *selfExpression;

    static SEL add_to_;
    static SEL bitwiseAnd_with_;
    static SEL bitwiseOr_with_;
    static SEL bitwiseXor_with_;
    static SEL leftshift_by_;
    static SEL rightshift_by_;
    static SEL onesComplement_;
    static SEL from_subtract_;
    static SEL multiply_by_;
    static SEL divide_by_;
    static SEL raise_toPower_;
    static SEL objectFrom_withIndex_;

    static NSFunctionExpression *binaryFunc(SEL selector, NSExpression *lhs, NSExpression *rhs);
    static NSExpression *negatedExpression(NSExpression *operand);
    static NSExpression *targetFunction(NSArray *arguments);
    static NSExpression *castFunction(NSArray *arguments);
    static NSExpression *concatKeypathExpressions(NSExpression *lhs, NSExpression *rhs);
    static SEL selectorFromIdentifier(NSString *name, NSUInteger argumentCount);
    static NSExpression *coerceObjectToExpression(argBlock args, NSString *formatType);
    static NSComparisonPredicateOptions parseComparisonOptions(NSString *optionString);
    static NSPredicate *comparisonPredicate(NSExpression *lhs, NSExpression *rhs, NSComparisonPredicateModifier modifier, NSPredicateOperatorType type, NSComparisonPredicateOptions options, SEL customSelector);

    @interface NSComparisonPredicate (Internal)
    + (NSPredicate *)predicateWithPredicateOperator:(NSPredicateOperator *)predicateOperator leftExpression:(NSExpression *)lhs rightExpression:(NSExpression *)rhs;
    @end

    #pragma clang diagnostic push
    #pragma clang diagnostic ignored "-Wunreachable-code"

#line 146 "NSPredicateParser.tab.c"

# ifndef YY_CAST
#  ifdef __cplusplus
#   define YY_CAST(Type, Val) static_cast<Type> (Val)
#   define YY_REINTERPRET_CAST(Type, Val) reinterpret_cast<Type> (Val)
#  else
#   define YY_CAST(Type, Val) ((Type) (Val))
#   define YY_REINTERPRET_CAST(Type, Val) ((Type) (Val))
#  endif
# endif
# ifndef YY_NULLPTR
#  if defined __cplusplus
#   if 201103L <= __cplusplus
#    define YY_NULLPTR nullptr
#   else
#    define YY_NULLPTR 0
#   endif
#  else
#   define YY_NULLPTR ((void*)0)
#  endif
# endif

#include "NSPredicateParser.tab.h"
/* Symbol kind.  */
enum yysymbol_kind_t
{
  YYSYMBOL_YYEMPTY = -2,
  YYSYMBOL_YYEOF = 0,                      /* "end of file"  */
  YYSYMBOL_YYerror = 1,                    /* error  */
  YYSYMBOL_YYUNDEF = 2,                    /* "invalid token"  */
  YYSYMBOL_LPAREN = 3,                     /* LPAREN  */
  YYSYMBOL_RPAREN = 4,                     /* RPAREN  */
  YYSYMBOL_LCURLY = 5,                     /* LCURLY  */
  YYSYMBOL_RCURLY = 6,                     /* RCURLY  */
  YYSYMBOL_LSQUARE = 7,                    /* LSQUARE  */
  YYSYMBOL_RSQUARE = 8,                    /* RSQUARE  */
  YYSYMBOL_EQUAL = 9,                      /* EQUAL  */
  YYSYMBOL_NOT_EQUAL = 10,                 /* NOT_EQUAL  */
  YYSYMBOL_LESS_THAN = 11,                 /* LESS_THAN  */
  YYSYMBOL_GREATER_THAN = 12,              /* GREATER_THAN  */
  YYSYMBOL_LESS_THAN_OR_EQUAL = 13,        /* LESS_THAN_OR_EQUAL  */
  YYSYMBOL_GREATER_THAN_OR_EQUAL = 14,     /* GREATER_THAN_OR_EQUAL  */
  YYSYMBOL_AND = 15,                       /* AND  */
  YYSYMBOL_OR = 16,                        /* OR  */
  YYSYMBOL_NOT = 17,                       /* NOT  */
  YYSYMBOL_PERIOD = 18,                    /* PERIOD  */
  YYSYMBOL_TILDE = 19,                     /* TILDE  */
  YYSYMBOL_BITOR = 20,                     /* BITOR  */
  YYSYMBOL_BITXOR = 21,                    /* BITXOR  */
  YYSYMBOL_BITAND = 22,                    /* BITAND  */
  YYSYMBOL_LSHIFT = 23,                    /* LSHIFT  */
  YYSYMBOL_RSHIFT = 24,                    /* RSHIFT  */
  YYSYMBOL_PLUS = 25,                      /* PLUS  */
  YYSYMBOL_MINUS = 26,                     /* MINUS  */
  YYSYMBOL_TIMES = 27,                     /* TIMES  */
  YYSYMBOL_DIVIDE = 28,                    /* DIVIDE  */
  YYSYMBOL_POWER = 29,                     /* POWER  */
  YYSYMBOL_ASSIGN = 30,                    /* ASSIGN  */
  YYSYMBOL_COMMA = 31,                     /* COMMA  */
  YYSYMBOL_DOLLAR = 32,                    /* DOLLAR  */
  YYSYMBOL_PERCENT = 33,                   /* PERCENT  */
  YYSYMBOL_BETWEEN = 34,                   /* BETWEEN  */
  YYSYMBOL_CONTAINS = 35,                  /* CONTAINS  */
  YYSYMBOL_IN = 36,                        /* IN  */
  YYSYMBOL_BEGINS_WITH = 37,               /* BEGINS_WITH  */
  YYSYMBOL_ENDS_WITH = 38,                 /* ENDS_WITH  */
  YYSYMBOL_LIKE = 39,                      /* LIKE  */
  YYSYMBOL_MATCHES = 40,                   /* MATCHES  */
  YYSYMBOL_ANY = 41,                       /* ANY  */
  YYSYMBOL_ALL = 42,                       /* ALL  */
  YYSYMBOL_NONE = 43,                      /* NONE  */
  YYSYMBOL_SOME = 44,                      /* SOME  */
  YYSYMBOL_TRUE_PREDICATE = 45,            /* TRUE_PREDICATE  */
  YYSYMBOL_FALSE_PREDICATE = 46,           /* FALSE_PREDICATE  */
  YYSYMBOL_NULL_TOK = 47,                  /* NULL_TOK  */
  YYSYMBOL_TRUE_TOK = 48,                  /* TRUE_TOK  */
  YYSYMBOL_FALSE_TOK = 49,                 /* FALSE_TOK  */
  YYSYMBOL_SELF = 50,                      /* SELF  */
  YYSYMBOL_SUBQUERY = 51,                  /* SUBQUERY  */
  YYSYMBOL_FUNCTION = 52,                  /* FUNCTION  */
  YYSYMBOL_TERNARY = 53,                   /* TERNARY  */
  YYSYMBOL_CAST = 54,                      /* CAST  */
  YYSYMBOL_FIRST = 55,                     /* FIRST  */
  YYSYMBOL_LAST = 56,                      /* LAST  */
  YYSYMBOL_SIZE = 57,                      /* SIZE  */
  YYSYMBOL_AT = 58,                        /* AT  */
  YYSYMBOL_NUMBER = 59,                    /* NUMBER  */
  YYSYMBOL_STRING = 60,                    /* STRING  */
  YYSYMBOL_IDENTIFIER = 61,                /* IDENTIFIER  */
  YYSYMBOL_CUSTOM_SELECTOR = 62,           /* CUSTOM_SELECTOR  */
  YYSYMBOL_NEGATION = 63,                  /* NEGATION  */
  YYSYMBOL_YYACCEPT = 64,                  /* $accept  */
  YYSYMBOL_Start = 65,                     /* Start  */
  YYSYMBOL_Predicate = 66,                 /* Predicate  */
  YYSYMBOL_CompoundPredicate = 67,         /* CompoundPredicate  */
  YYSYMBOL_ComparisonPredicate = 68,       /* ComparisonPredicate  */
  YYSYMBOL_UnqualifiedComparisonPredicate = 69, /* UnqualifiedComparisonPredicate  */
  YYSYMBOL_Operator = 70,                  /* Operator  */
  YYSYMBOL_OperatorWithOptions = 71,       /* OperatorWithOptions  */
  YYSYMBOL_OperatorType = 72,              /* OperatorType  */
  YYSYMBOL_Expression = 73,                /* Expression  */
  YYSYMBOL_BinaryExpression = 74,          /* BinaryExpression  */
  YYSYMBOL_Index = 75,                     /* Index  */
  YYSYMBOL_KeypathExpression = 76,         /* KeypathExpression  */
  YYSYMBOL_ValueExpression = 77,           /* ValueExpression  */
  YYSYMBOL_ExpressionList = 78,            /* ExpressionList  */
  YYSYMBOL_Format = 79,                    /* Format  */
  YYSYMBOL_Variable = 80                   /* Variable  */
};
typedef enum yysymbol_kind_t yysymbol_kind_t;




#ifdef short
# undef short
#endif

/* On compilers that do not define __PTRDIFF_MAX__ etc., make sure
   <limits.h> and (if available) <stdint.h> are included
   so that the code can choose integer types of a good width.  */

#ifndef __PTRDIFF_MAX__
# include <limits.h> /* INFRINGES ON USER NAME SPACE */
# if defined __STDC_VERSION__ && 199901 <= __STDC_VERSION__
#  include <stdint.h> /* INFRINGES ON USER NAME SPACE */
#  define YY_STDINT_H
# endif
#endif

/* Narrow types that promote to a signed type and that can represent a
   signed or unsigned integer of at least N bits.  In tables they can
   save space and decrease cache pressure.  Promoting to a signed type
   helps avoid bugs in integer arithmetic.  */

#ifdef __INT_LEAST8_MAX__
typedef __INT_LEAST8_TYPE__ yytype_int8;
#elif defined YY_STDINT_H
typedef int_least8_t yytype_int8;
#else
typedef signed char yytype_int8;
#endif

#ifdef __INT_LEAST16_MAX__
typedef __INT_LEAST16_TYPE__ yytype_int16;
#elif defined YY_STDINT_H
typedef int_least16_t yytype_int16;
#else
typedef short yytype_int16;
#endif

/* Work around bug in HP-UX 11.23, which defines these macros
   incorrectly for preprocessor constants.  This workaround can likely
   be removed in 2023, as HPE has promised support for HP-UX 11.23
   (aka HP-UX 11i v2) only through the end of 2022; see Table 2 of
   <https://h20195.www2.hpe.com/V2/getpdf.aspx/4AA4-7673ENW.pdf>.  */
#ifdef __hpux
# undef UINT_LEAST8_MAX
# undef UINT_LEAST16_MAX
# define UINT_LEAST8_MAX 255
# define UINT_LEAST16_MAX 65535
#endif

#if defined __UINT_LEAST8_MAX__ && __UINT_LEAST8_MAX__ <= __INT_MAX__
typedef __UINT_LEAST8_TYPE__ yytype_uint8;
#elif (!defined __UINT_LEAST8_MAX__ && defined YY_STDINT_H \
       && UINT_LEAST8_MAX <= INT_MAX)
typedef uint_least8_t yytype_uint8;
#elif !defined __UINT_LEAST8_MAX__ && UCHAR_MAX <= INT_MAX
typedef unsigned char yytype_uint8;
#else
typedef short yytype_uint8;
#endif

#if defined __UINT_LEAST16_MAX__ && __UINT_LEAST16_MAX__ <= __INT_MAX__
typedef __UINT_LEAST16_TYPE__ yytype_uint16;
#elif (!defined __UINT_LEAST16_MAX__ && defined YY_STDINT_H \
       && UINT_LEAST16_MAX <= INT_MAX)
typedef uint_least16_t yytype_uint16;
#elif !defined __UINT_LEAST16_MAX__ && USHRT_MAX <= INT_MAX
typedef unsigned short yytype_uint16;
#else
typedef int yytype_uint16;
#endif

#ifndef YYPTRDIFF_T
# if defined __PTRDIFF_TYPE__ && defined __PTRDIFF_MAX__
#  define YYPTRDIFF_T __PTRDIFF_TYPE__
#  define YYPTRDIFF_MAXIMUM __PTRDIFF_MAX__
# elif defined PTRDIFF_MAX
#  ifndef ptrdiff_t
#   include <stddef.h> /* INFRINGES ON USER NAME SPACE */
#  endif
#  define YYPTRDIFF_T ptrdiff_t
#  define YYPTRDIFF_MAXIMUM PTRDIFF_MAX
# else
#  define YYPTRDIFF_T long
#  define YYPTRDIFF_MAXIMUM LONG_MAX
# endif
#endif

#ifndef YYSIZE_T
# ifdef __SIZE_TYPE__
#  define YYSIZE_T __SIZE_TYPE__
# elif defined size_t
#  define YYSIZE_T size_t
# elif defined __STDC_VERSION__ && 199901 <= __STDC_VERSION__
#  include <stddef.h> /* INFRINGES ON USER NAME SPACE */
#  define YYSIZE_T size_t
# else
#  define YYSIZE_T unsigned
# endif
#endif

#define YYSIZE_MAXIMUM                                  \
  YY_CAST (YYPTRDIFF_T,                                 \
           (YYPTRDIFF_MAXIMUM < YY_CAST (YYSIZE_T, -1)  \
            ? YYPTRDIFF_MAXIMUM                         \
            : YY_CAST (YYSIZE_T, -1)))

#define YYSIZEOF(X) YY_CAST (YYPTRDIFF_T, sizeof (X))


/* Stored state numbers (used for stacks). */
typedef yytype_uint8 yy_state_t;

/* State numbers in computations.  */
typedef int yy_state_fast_t;

#ifndef YY_
# if defined YYENABLE_NLS && YYENABLE_NLS
#  if ENABLE_NLS
#   include <libintl.h> /* INFRINGES ON USER NAME SPACE */
#   define YY_(Msgid) dgettext ("bison-runtime", Msgid)
#  endif
# endif
# ifndef YY_
#  define YY_(Msgid) Msgid
# endif
#endif


#ifndef YY_ATTRIBUTE_PURE
# if defined __GNUC__ && 2 < __GNUC__ + (96 <= __GNUC_MINOR__)
#  define YY_ATTRIBUTE_PURE __attribute__ ((__pure__))
# else
#  define YY_ATTRIBUTE_PURE
# endif
#endif

#ifndef YY_ATTRIBUTE_UNUSED
# if defined __GNUC__ && 2 < __GNUC__ + (7 <= __GNUC_MINOR__)
#  define YY_ATTRIBUTE_UNUSED __attribute__ ((__unused__))
# else
#  define YY_ATTRIBUTE_UNUSED
# endif
#endif

/* Suppress unused-variable warnings by "using" E.  */
#if ! defined lint || defined __GNUC__
# define YY_USE(E) ((void) (E))
#else
# define YY_USE(E) /* empty */
#endif

/* Suppress an incorrect diagnostic about yylval being uninitialized.  */
#if defined __GNUC__ && ! defined __ICC && 406 <= __GNUC__ * 100 + __GNUC_MINOR__
# if __GNUC__ * 100 + __GNUC_MINOR__ < 407
#  define YY_IGNORE_MAYBE_UNINITIALIZED_BEGIN                           \
    _Pragma ("GCC diagnostic push")                                     \
    _Pragma ("GCC diagnostic ignored \"-Wuninitialized\"")
# else
#  define YY_IGNORE_MAYBE_UNINITIALIZED_BEGIN                           \
    _Pragma ("GCC diagnostic push")                                     \
    _Pragma ("GCC diagnostic ignored \"-Wuninitialized\"")              \
    _Pragma ("GCC diagnostic ignored \"-Wmaybe-uninitialized\"")
# endif
# define YY_IGNORE_MAYBE_UNINITIALIZED_END      \
    _Pragma ("GCC diagnostic pop")
#else
# define YY_INITIAL_VALUE(Value) Value
#endif
#ifndef YY_IGNORE_MAYBE_UNINITIALIZED_BEGIN
# define YY_IGNORE_MAYBE_UNINITIALIZED_BEGIN
# define YY_IGNORE_MAYBE_UNINITIALIZED_END
#endif
#ifndef YY_INITIAL_VALUE
# define YY_INITIAL_VALUE(Value) /* Nothing. */
#endif

#if defined __cplusplus && defined __GNUC__ && ! defined __ICC && 6 <= __GNUC__
# define YY_IGNORE_USELESS_CAST_BEGIN                          \
    _Pragma ("GCC diagnostic push")                            \
    _Pragma ("GCC diagnostic ignored \"-Wuseless-cast\"")
# define YY_IGNORE_USELESS_CAST_END            \
    _Pragma ("GCC diagnostic pop")
#endif
#ifndef YY_IGNORE_USELESS_CAST_BEGIN
# define YY_IGNORE_USELESS_CAST_BEGIN
# define YY_IGNORE_USELESS_CAST_END
#endif


#define YY_ASSERT(E) ((void) (0 && (E)))

#if !defined yyoverflow

/* The parser invokes alloca or malloc; define the necessary symbols.  */

# ifdef YYSTACK_USE_ALLOCA
#  if YYSTACK_USE_ALLOCA
#   ifdef __GNUC__
#    define YYSTACK_ALLOC __builtin_alloca
#   elif defined __BUILTIN_VA_ARG_INCR
#    include <alloca.h> /* INFRINGES ON USER NAME SPACE */
#   elif defined _AIX
#    define YYSTACK_ALLOC __alloca
#   elif defined _MSC_VER
#    include <malloc.h> /* INFRINGES ON USER NAME SPACE */
#    define alloca _alloca
#   else
#    define YYSTACK_ALLOC alloca
#    if ! defined _ALLOCA_H && ! defined EXIT_SUCCESS
#     include <stdlib.h> /* INFRINGES ON USER NAME SPACE */
      /* Use EXIT_SUCCESS as a witness for stdlib.h.  */
#     ifndef EXIT_SUCCESS
#      define EXIT_SUCCESS 0
#     endif
#    endif
#   endif
#  endif
# endif

# ifdef YYSTACK_ALLOC
   /* Pacify GCC's 'empty if-body' warning.  */
#  define YYSTACK_FREE(Ptr) do { /* empty */; } while (0)
#  ifndef YYSTACK_ALLOC_MAXIMUM
    /* The OS might guarantee only one guard page at the bottom of the stack,
       and a page size can be as small as 4096 bytes.  So we cannot safely
       invoke alloca (N) if N exceeds 4096.  Use a slightly smaller number
       to allow for a few compiler-allocated temporary stack slots.  */
#   define YYSTACK_ALLOC_MAXIMUM 4032 /* reasonable circa 2006 */
#  endif
# else
#  define YYSTACK_ALLOC YYMALLOC
#  define YYSTACK_FREE YYFREE
#  ifndef YYSTACK_ALLOC_MAXIMUM
#   define YYSTACK_ALLOC_MAXIMUM YYSIZE_MAXIMUM
#  endif
#  if (defined __cplusplus && ! defined EXIT_SUCCESS \
       && ! ((defined YYMALLOC || defined malloc) \
             && (defined YYFREE || defined free)))
#   include <stdlib.h> /* INFRINGES ON USER NAME SPACE */
#   ifndef EXIT_SUCCESS
#    define EXIT_SUCCESS 0
#   endif
#  endif
#  ifndef YYMALLOC
#   define YYMALLOC malloc
#   if ! defined malloc && ! defined EXIT_SUCCESS
void *malloc (YYSIZE_T); /* INFRINGES ON USER NAME SPACE */
#   endif
#  endif
#  ifndef YYFREE
#   define YYFREE free
#   if ! defined free && ! defined EXIT_SUCCESS
void free (void *); /* INFRINGES ON USER NAME SPACE */
#   endif
#  endif
# endif
#endif /* !defined yyoverflow */

#if (! defined yyoverflow \
     && (! defined __cplusplus \
         || (defined YYSTYPE_IS_TRIVIAL && YYSTYPE_IS_TRIVIAL)))

/* A type that is properly aligned for any stack member.  */
union yyalloc
{
  yy_state_t yyss_alloc;
  YYSTYPE yyvs_alloc;
};

/* The size of the maximum gap between one aligned stack and the next.  */
# define YYSTACK_GAP_MAXIMUM (YYSIZEOF (union yyalloc) - 1)

/* The size of an array large to enough to hold all stacks, each with
   N elements.  */
# define YYSTACK_BYTES(N) \
     ((N) * (YYSIZEOF (yy_state_t) + YYSIZEOF (YYSTYPE)) \
      + YYSTACK_GAP_MAXIMUM)

# define YYCOPY_NEEDED 1

/* Relocate STACK from its old location to the new one.  The
   local variables YYSIZE and YYSTACKSIZE give the old and new number of
   elements in the stack, and YYPTR gives the new location of the
   stack.  Advance YYPTR to a properly aligned location for the next
   stack.  */
# define YYSTACK_RELOCATE(Stack_alloc, Stack)                           \
    do                                                                  \
      {                                                                 \
        YYPTRDIFF_T yynewbytes;                                         \
        YYCOPY (&yyptr->Stack_alloc, Stack, yysize);                    \
        Stack = &yyptr->Stack_alloc;                                    \
        yynewbytes = yystacksize * YYSIZEOF (*Stack) + YYSTACK_GAP_MAXIMUM; \
        yyptr += yynewbytes / YYSIZEOF (*yyptr);                        \
      }                                                                 \
    while (0)

#endif

#if defined YYCOPY_NEEDED && YYCOPY_NEEDED
/* Copy COUNT objects from SRC to DST.  The source and destination do
   not overlap.  */
# ifndef YYCOPY
#  if defined __GNUC__ && 1 < __GNUC__
#   define YYCOPY(Dst, Src, Count) \
      __builtin_memcpy (Dst, Src, YY_CAST (YYSIZE_T, (Count)) * sizeof (*(Src)))
#  else
#   define YYCOPY(Dst, Src, Count)              \
      do                                        \
        {                                       \
          YYPTRDIFF_T yyi;                      \
          for (yyi = 0; yyi < (Count); yyi++)   \
            (Dst)[yyi] = (Src)[yyi];            \
        }                                       \
      while (0)
#  endif
# endif
#endif /* !YYCOPY_NEEDED */

/* YYFINAL -- State number of the termination state.  */
#define YYFINAL  64
/* YYLAST -- Last index in YYTABLE.  */
#define YYLAST   539

/* YYNTOKENS -- Number of terminals.  */
#define YYNTOKENS  64
/* YYNNTS -- Number of nonterminals.  */
#define YYNNTS  17
/* YYNRULES -- Number of rules.  */
#define YYNRULES  82
/* YYNSTATES -- Number of states.  */
#define YYNSTATES  147

/* YYMAXUTOK -- Last valid token kind.  */
#define YYMAXUTOK   318


/* YYTRANSLATE(TOKEN-NUM) -- Symbol number corresponding to TOKEN-NUM
   as returned by yylex, with out-of-bounds checking.  */
#define YYTRANSLATE(YYX)                                \
  (0 <= (YYX) && (YYX) <= YYMAXUTOK                     \
   ? YY_CAST (yysymbol_kind_t, yytranslate[YYX])        \
   : YYSYMBOL_YYUNDEF)

/* YYTRANSLATE[TOKEN-NUM] -- Symbol number corresponding to TOKEN-NUM
   as returned by yylex.  */
static const yytype_int8 yytranslate[] =
{
       0,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     1,     2,     3,     4,
       5,     6,     7,     8,     9,    10,    11,    12,    13,    14,
      15,    16,    17,    18,    19,    20,    21,    22,    23,    24,
      25,    26,    27,    28,    29,    30,    31,    32,    33,    34,
      35,    36,    37,    38,    39,    40,    41,    42,    43,    44,
      45,    46,    47,    48,    49,    50,    51,    52,    53,    54,
      55,    56,    57,    58,    59,    60,    61,    62,    63
};

#if YYDEBUG
/* YYRLINE[YYN] -- Source line where rule number YYN was defined.  */
static const yytype_int16 yyrline[] =
{
       0,   226,   226,   229,   230,   231,   232,   233,   236,   237,
     238,   241,   242,   243,   244,   245,   248,   251,   252,   253,
     256,   257,   260,   261,   262,   263,   264,   265,   266,   267,
     268,   269,   270,   271,   274,   275,   276,   277,   278,   279,
     280,   281,   282,   283,   284,   285,   286,   287,   290,   291,
     292,   293,   294,   295,   296,   297,   298,   299,   300,   301,
     302,   305,   308,   309,   310,   313,   314,   315,   316,   317,
     318,   319,   320,   321,   322,   323,   324,   325,   328,   329,
     332,   333,   336
};
#endif

/** Accessing symbol of state STATE.  */
#define YY_ACCESSING_SYMBOL(State) YY_CAST (yysymbol_kind_t, yystos[State])

#if YYDEBUG || 0
/* The user-facing name of the symbol whose (internal) number is
   YYSYMBOL.  No bounds checking.  */
static const char *yysymbol_name (yysymbol_kind_t yysymbol) YY_ATTRIBUTE_UNUSED;

/* YYTNAME[SYMBOL-NUM] -- String name of the symbol SYMBOL-NUM.
   First, the terminals, then, starting at YYNTOKENS, nonterminals.  */
static const char *const yytname[] =
{
  "\"end of file\"", "error", "\"invalid token\"", "LPAREN", "RPAREN",
  "LCURLY", "RCURLY", "LSQUARE", "RSQUARE", "EQUAL", "NOT_EQUAL",
  "LESS_THAN", "GREATER_THAN", "LESS_THAN_OR_EQUAL",
  "GREATER_THAN_OR_EQUAL", "AND", "OR", "NOT", "PERIOD", "TILDE", "BITOR",
  "BITXOR", "BITAND", "LSHIFT", "RSHIFT", "PLUS", "MINUS", "TIMES",
  "DIVIDE", "POWER", "ASSIGN", "COMMA", "DOLLAR", "PERCENT", "BETWEEN",
  "CONTAINS", "IN", "BEGINS_WITH", "ENDS_WITH", "LIKE", "MATCHES", "ANY",
  "ALL", "NONE", "SOME", "TRUE_PREDICATE", "FALSE_PREDICATE", "NULL_TOK",
  "TRUE_TOK", "FALSE_TOK", "SELF", "SUBQUERY", "FUNCTION", "TERNARY",
  "CAST", "FIRST", "LAST", "SIZE", "AT", "NUMBER", "STRING", "IDENTIFIER",
  "CUSTOM_SELECTOR", "NEGATION", "$accept", "Start", "Predicate",
  "CompoundPredicate", "ComparisonPredicate",
  "UnqualifiedComparisonPredicate", "Operator", "OperatorWithOptions",
  "OperatorType", "Expression", "BinaryExpression", "Index",
  "KeypathExpression", "ValueExpression", "ExpressionList", "Format",
  "Variable", YY_NULLPTR
};

static const char *
yysymbol_name (yysymbol_kind_t yysymbol)
{
  return yytname[yysymbol];
}
#endif

#define YYPACT_NINF (-60)

#define yypact_value_is_default(Yyn) \
  ((Yyn) == YYPACT_NINF)

#define YYTABLE_NINF (-1)

#define yytable_value_is_error(Yyn) \
  0

/* YYPACT[STATE-NUM] -- Index in YYTABLE of the portion describing
   STATE-NUM.  */
static const yytype_int16 yypact[] =
{
     106,   106,   166,   106,   406,   406,   -59,   -52,   406,   406,
     406,   406,   -60,   -60,   -60,   -60,   -60,   -60,     5,    14,
      37,    55,   -60,   -60,   -60,   -47,   -60,   -60,    57,    61,
      50,    52,   -60,   -60,   -60,   462,   -60,   -60,   -60,    25,
      86,     9,   406,   -60,   242,    22,   -60,   -60,   -60,   -60,
     -60,   -60,   -60,   -60,   -60,   -60,   -60,   406,   226,   106,
     406,   -60,   286,   346,   -60,   106,   106,   406,   -60,   -60,
     -60,   -60,   -60,   -60,   406,   406,   406,   406,   406,   406,
     406,   406,   406,   406,   406,   -60,   -60,   -60,   -60,   -60,
     -60,   -60,   -60,   406,   -60,    65,   406,   -60,   -60,    92,
     -60,   406,   485,   -60,     8,    -5,    11,   -60,    20,   -60,
      21,   -60,    69,   242,    77,   -60,    79,    79,    79,    79,
      79,   115,   115,   117,   117,    47,   242,    26,   242,   242,
      56,   -60,   406,   -60,   -60,   -60,   -60,    90,    72,   508,
     -60,   106,   406,   172,   182,   -60,   -60
};

/* YYDEFACT[STATE-NUM] -- Default reduction number in state STATE-NUM.
   Performed when YYTABLE does not specify something else to do.  Zero
   means the default is an error.  */
static const yytype_int8 yydefact[] =
{
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     5,     6,    69,    70,    71,    72,     0,     0,
       0,     0,    73,    74,    75,     0,    66,    65,    62,     0,
       0,     2,     4,     3,    11,     0,    34,    45,    46,    68,
       0,     0,     0,    76,    78,     0,    10,    59,    58,    82,
      80,    81,    67,    12,    14,    15,    13,     0,     0,     0,
       0,    63,     0,     0,     1,     0,     0,     0,    22,    23,
      24,    25,    26,    27,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,    17,    28,    29,    30,    31,
      32,    33,    19,     0,    18,    20,     0,     7,    47,     0,
      77,     0,     0,    40,     0,     0,     0,    35,     0,    37,
       0,     8,     9,    61,     0,    64,    53,    54,    52,    55,
      56,    51,    57,    49,    50,    48,    16,     0,    44,    79,
       0,    41,     0,    43,    36,    38,    60,     0,     0,     0,
      21,     0,     0,     0,     0,    39,    42
};

/* YYPGOTO[NTERM-NUM].  */
static const yytype_int8 yypgoto[] =
{
     -60,   -60,     4,   -60,   -60,   118,   -60,   -60,   -60,    -1,
     -60,   -60,   -60,   -60,    31,   -60,     0
};

/* YYDEFGOTO[NTERM-NUM].  */
static const yytype_int8 yydefgoto[] =
{
       0,    30,    31,    32,    33,    34,    93,    94,    95,    35,
      36,   114,    37,    38,    45,    52,    39
};

/* YYTABLE[YYPACT[STATE-NUM]] -- What to do in state STATE-NUM.  If
   positive, shift that token.  If negative, reduce the rule whose
   number is the opposite.  If YYTABLE_NINF, syntax error.  */
static const yytype_uint8 yytable[] =
{
      41,    44,    49,    47,    48,    40,    50,    46,    57,    51,
      65,    66,   131,    98,    61,   133,    67,    58,    68,    69,
      70,    71,    72,    73,   134,   135,   132,    74,   100,    75,
      76,    77,    78,    79,    80,    81,    82,    83,    84,   101,
      59,    99,   101,    85,    86,    87,    88,    89,    90,    91,
      64,   101,   101,   101,    67,    96,   102,    44,    60,    44,
      62,    44,    44,   105,    63,    74,   113,    65,    66,   111,
     112,    92,   127,   115,   116,   117,   118,   119,   120,   121,
     122,   123,   124,   125,    65,   136,    67,   137,     6,   104,
      97,   106,   126,   108,   110,   128,    98,    74,   140,    67,
     129,    65,    66,   141,    80,    81,    82,    83,    84,     1,
      74,     2,    75,    76,    77,    78,    79,    80,    81,    82,
      83,    84,    67,     3,    67,     4,    53,    54,    55,    56,
     138,   139,     5,    74,     0,    74,     0,     0,     6,     7,
       0,   144,    82,    83,    84,   143,    84,     8,     9,    10,
      11,    12,    13,    14,    15,    16,    17,    18,    19,    20,
      21,    22,    23,    24,    25,    26,    27,    28,    29,    42,
       0,     2,    43,     0,     0,     0,   145,     0,     0,     0,
       0,     0,     0,     0,     0,     4,   146,    65,    66,    67,
       0,     0,     5,     0,     0,     0,     0,     0,     6,     7,
      74,     0,    75,    76,    77,    78,    79,    80,    81,    82,
      83,    84,     0,    14,    15,    16,    17,    18,    19,    20,
      21,    22,    23,    24,    25,    26,    27,    28,    29,    42,
     103,     2,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     4,     0,     0,     0,    67,
       0,     0,     5,     0,     0,     0,     0,     0,     6,     7,
      74,     0,    75,    76,    77,    78,    79,    80,    81,    82,
      83,    84,     0,    14,    15,    16,    17,    18,    19,    20,
      21,    22,    23,    24,    25,    26,    27,    28,    29,    42,
     107,     2,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     4,     0,     0,     0,     0,
       0,     0,     5,     0,     0,     0,     0,     0,     6,     7,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,    14,    15,    16,    17,    18,    19,    20,
      21,    22,    23,    24,    25,    26,    27,    28,    29,    42,
     109,     2,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     4,     0,     0,     0,     0,
       0,     0,     5,     0,     0,     0,     0,     0,     6,     7,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,    14,    15,    16,    17,    18,    19,    20,
      21,    22,    23,    24,    25,    26,    27,    28,    29,    42,
       0,     2,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,     0,     0,     4,     0,     0,     0,     0,
       0,     0,     5,     0,     0,     0,     0,     0,     6,     7,
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     0,     0,    14,    15,    16,    17,    18,    19,    20,
      21,    22,    23,    24,    25,    26,    27,    28,    29,    67,
       0,    68,    69,    70,    71,    72,    73,     0,     0,     0,
      74,     0,    75,    76,    77,    78,    79,    80,    81,    82,
      83,    84,    67,     0,     0,     0,    85,    86,    87,    88,
      89,    90,    91,    74,     0,    75,    76,    77,    78,    79,
      80,    81,    82,    83,    84,    67,   130,     0,     0,     0,
       0,     0,     0,     0,    92,     0,    74,     0,    75,    76,
      77,    78,    79,    80,    81,    82,    83,    84,     0,   142
};

static const yytype_int16 yycheck[] =
{
       1,     2,    61,     4,     5,     1,    58,     3,     3,    61,
      15,    16,     4,     4,    61,     4,     7,     3,     9,    10,
      11,    12,    13,    14,     4,     4,    31,    18,     6,    20,
      21,    22,    23,    24,    25,    26,    27,    28,    29,    31,
       3,    42,    31,    34,    35,    36,    37,    38,    39,    40,
       0,    31,    31,    31,     7,    30,    57,    58,     3,    60,
       3,    62,    63,    59,     3,    18,    67,    15,    16,    65,
      66,    62,     7,    74,    75,    76,    77,    78,    79,    80,
      81,    82,    83,    84,    15,     8,     7,    61,    32,    58,
       4,    60,    93,    62,    63,    96,     4,    18,     8,     7,
     101,    15,    16,    31,    25,    26,    27,    28,    29,     3,
      18,     5,    20,    21,    22,    23,    24,    25,    26,    27,
      28,    29,     7,    17,     7,    19,     8,     9,    10,    11,
     130,   132,    26,    18,    -1,    18,    -1,    -1,    32,    33,
      -1,   142,    27,    28,    29,   141,    29,    41,    42,    43,
      44,    45,    46,    47,    48,    49,    50,    51,    52,    53,
      54,    55,    56,    57,    58,    59,    60,    61,    62,     3,
      -1,     5,     6,    -1,    -1,    -1,     4,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    19,     4,    15,    16,     7,
      -1,    -1,    26,    -1,    -1,    -1,    -1,    -1,    32,    33,
      18,    -1,    20,    21,    22,    23,    24,    25,    26,    27,
      28,    29,    -1,    47,    48,    49,    50,    51,    52,    53,
      54,    55,    56,    57,    58,    59,    60,    61,    62,     3,
       4,     5,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    19,    -1,    -1,    -1,     7,
      -1,    -1,    26,    -1,    -1,    -1,    -1,    -1,    32,    33,
      18,    -1,    20,    21,    22,    23,    24,    25,    26,    27,
      28,    29,    -1,    47,    48,    49,    50,    51,    52,    53,
      54,    55,    56,    57,    58,    59,    60,    61,    62,     3,
       4,     5,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    19,    -1,    -1,    -1,    -1,
      -1,    -1,    26,    -1,    -1,    -1,    -1,    -1,    32,    33,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    47,    48,    49,    50,    51,    52,    53,
      54,    55,    56,    57,    58,    59,    60,    61,    62,     3,
       4,     5,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    19,    -1,    -1,    -1,    -1,
      -1,    -1,    26,    -1,    -1,    -1,    -1,    -1,    32,    33,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    47,    48,    49,    50,    51,    52,    53,
      54,    55,    56,    57,    58,    59,    60,    61,    62,     3,
      -1,     5,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    -1,    19,    -1,    -1,    -1,    -1,
      -1,    -1,    26,    -1,    -1,    -1,    -1,    -1,    32,    33,
      -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,    -1,
      -1,    -1,    -1,    47,    48,    49,    50,    51,    52,    53,
      54,    55,    56,    57,    58,    59,    60,    61,    62,     7,
      -1,     9,    10,    11,    12,    13,    14,    -1,    -1,    -1,
      18,    -1,    20,    21,    22,    23,    24,    25,    26,    27,
      28,    29,     7,    -1,    -1,    -1,    34,    35,    36,    37,
      38,    39,    40,    18,    -1,    20,    21,    22,    23,    24,
      25,    26,    27,    28,    29,     7,    31,    -1,    -1,    -1,
      -1,    -1,    -1,    -1,    62,    -1,    18,    -1,    20,    21,
      22,    23,    24,    25,    26,    27,    28,    29,    -1,    31
};

/* YYSTOS[STATE-NUM] -- The symbol kind of the accessing symbol of
   state STATE-NUM.  */
static const yytype_int8 yystos[] =
{
       0,     3,     5,    17,    19,    26,    32,    33,    41,    42,
      43,    44,    45,    46,    47,    48,    49,    50,    51,    52,
      53,    54,    55,    56,    57,    58,    59,    60,    61,    62,
      65,    66,    67,    68,    69,    73,    74,    76,    77,    80,
      66,    73,     3,     6,    73,    78,    66,    73,    73,    61,
      58,    61,    79,    69,    69,    69,    69,     3,     3,     3,
       3,    61,     3,     3,     0,    15,    16,     7,     9,    10,
      11,    12,    13,    14,    18,    20,    21,    22,    23,    24,
      25,    26,    27,    28,    29,    34,    35,    36,    37,    38,
      39,    40,    62,    70,    71,    72,    30,     4,     4,    73,
       6,    31,    73,     4,    78,    66,    78,     4,    78,     4,
      78,    66,    66,    73,    75,    73,    73,    73,    73,    73,
      73,    73,    73,    73,    73,    73,    73,     7,    73,    73,
      31,     4,    31,     4,     4,     4,     8,    61,    80,    73,
       8,    31,    31,    66,    73,     4,     4
};

/* YYR1[RULE-NUM] -- Symbol kind of the left-hand side of rule RULE-NUM.  */
static const yytype_int8 yyr1[] =
{
       0,    64,    65,    66,    66,    66,    66,    66,    67,    67,
      67,    68,    68,    68,    68,    68,    69,    70,    70,    70,
      71,    71,    72,    72,    72,    72,    72,    72,    72,    72,
      72,    72,    72,    72,    73,    73,    73,    73,    73,    73,
      73,    73,    73,    73,    73,    73,    73,    73,    74,    74,
      74,    74,    74,    74,    74,    74,    74,    74,    74,    74,
      74,    75,    76,    76,    76,    77,    77,    77,    77,    77,
      77,    77,    77,    77,    77,    77,    77,    77,    78,    78,
      79,    79,    80
};

/* YYR2[RULE-NUM] -- Number of symbols on the right-hand side of rule RULE-NUM.  */
static const yytype_int8 yyr2[] =
{
       0,     2,     1,     1,     1,     1,     1,     3,     3,     3,
       2,     1,     2,     2,     2,     2,     3,     1,     1,     1,
       1,     4,     1,     1,     1,     1,     1,     1,     1,     1,
       1,     1,     1,     1,     1,     3,     4,     3,     4,     8,
       3,     4,     8,     4,     3,     1,     1,     3,     3,     3,
       3,     3,     3,     3,     3,     3,     3,     3,     2,     2,
       4,     1,     1,     2,     3,     1,     1,     2,     1,     1,
       1,     1,     1,     1,     1,     1,     2,     3,     1,     3,
       1,     1,     2
};


enum { YYENOMEM = -2 };

#define yyerrok         (yyerrstatus = 0)
#define yyclearin       (yychar = YYEMPTY)

#define YYACCEPT        goto yyacceptlab
#define YYABORT         goto yyabortlab
#define YYERROR         goto yyerrorlab
#define YYNOMEM         goto yyexhaustedlab


#define YYRECOVERING()  (!!yyerrstatus)

#define YYBACKUP(Token, Value)                                    \
  do                                                              \
    if (yychar == YYEMPTY)                                        \
      {                                                           \
        yychar = (Token);                                         \
        yylval = (Value);                                         \
        YYPOPSTACK (yylen);                                       \
        yystate = *yyssp;                                         \
        goto yybackup;                                            \
      }                                                           \
    else                                                          \
      {                                                           \
        yyerror (scanner, args, predicate, YY_("syntax error: cannot back up")); \
        YYERROR;                                                  \
      }                                                           \
  while (0)

/* Backward compatibility with an undocumented macro.
   Use YYerror or YYUNDEF. */
#define YYERRCODE YYUNDEF


/* Enable debugging if requested.  */
#if YYDEBUG

# ifndef YYFPRINTF
#  include <stdio.h> /* INFRINGES ON USER NAME SPACE */
#  define YYFPRINTF fprintf
# endif

# define YYDPRINTF(Args)                        \
do {                                            \
  if (yydebug)                                  \
    YYFPRINTF Args;                             \
} while (0)




# define YY_SYMBOL_PRINT(Title, Kind, Value, Location)                    \
do {                                                                      \
  if (yydebug)                                                            \
    {                                                                     \
      YYFPRINTF (stderr, "%s ", Title);                                   \
      yy_symbol_print (stderr,                                            \
                  Kind, Value, scanner, args, predicate); \
      YYFPRINTF (stderr, "\n");                                           \
    }                                                                     \
} while (0)


/*-----------------------------------.
| Print this symbol's value on YYO.  |
`-----------------------------------*/

static void
yy_symbol_value_print (FILE *yyo,
                       yysymbol_kind_t yykind, YYSTYPE const * const yyvaluep, yyscan_t scanner, argBlock args, NSPredicate **predicate)
{
  FILE *yyoutput = yyo;
  YY_USE (yyoutput);
  YY_USE (scanner);
  YY_USE (args);
  YY_USE (predicate);
  if (!yyvaluep)
    return;
  YY_IGNORE_MAYBE_UNINITIALIZED_BEGIN
  YY_USE (yykind);
  YY_IGNORE_MAYBE_UNINITIALIZED_END
}


/*---------------------------.
| Print this symbol on YYO.  |
`---------------------------*/

static void
yy_symbol_print (FILE *yyo,
                 yysymbol_kind_t yykind, YYSTYPE const * const yyvaluep, yyscan_t scanner, argBlock args, NSPredicate **predicate)
{
  YYFPRINTF (yyo, "%s %s (",
             yykind < YYNTOKENS ? "token" : "nterm", yysymbol_name (yykind));

  yy_symbol_value_print (yyo, yykind, yyvaluep, scanner, args, predicate);
  YYFPRINTF (yyo, ")");
}

/*------------------------------------------------------------------.
| yy_stack_print -- Print the state stack from its BOTTOM up to its |
| TOP (included).                                                   |
`------------------------------------------------------------------*/

static void
yy_stack_print (yy_state_t *yybottom, yy_state_t *yytop)
{
  YYFPRINTF (stderr, "Stack now");
  for (; yybottom <= yytop; yybottom++)
    {
      int yybot = *yybottom;
      YYFPRINTF (stderr, " %d", yybot);
    }
  YYFPRINTF (stderr, "\n");
}

# define YY_STACK_PRINT(Bottom, Top)                            \
do {                                                            \
  if (yydebug)                                                  \
    yy_stack_print ((Bottom), (Top));                           \
} while (0)


/*------------------------------------------------.
| Report that the YYRULE is going to be reduced.  |
`------------------------------------------------*/

static void
yy_reduce_print (yy_state_t *yyssp, YYSTYPE *yyvsp,
                 int yyrule, yyscan_t scanner, argBlock args, NSPredicate **predicate)
{
  int yylno = yyrline[yyrule];
  int yynrhs = yyr2[yyrule];
  int yyi;
  YYFPRINTF (stderr, "Reducing stack by rule %d (line %d):\n",
             yyrule - 1, yylno);
  /* The symbols being reduced.  */
  for (yyi = 0; yyi < yynrhs; yyi++)
    {
      YYFPRINTF (stderr, "   $%d = ", yyi + 1);
      yy_symbol_print (stderr,
                       YY_ACCESSING_SYMBOL (+yyssp[yyi + 1 - yynrhs]),
                       &yyvsp[(yyi + 1) - (yynrhs)], scanner, args, predicate);
      YYFPRINTF (stderr, "\n");
    }
}

# define YY_REDUCE_PRINT(Rule)          \
do {                                    \
  if (yydebug)                          \
    yy_reduce_print (yyssp, yyvsp, Rule, scanner, args, predicate); \
} while (0)

/* Nonzero means print parse trace.  It is left uninitialized so that
   multiple parsers can coexist.  */
int yydebug;
#else /* !YYDEBUG */
# define YYDPRINTF(Args) ((void) 0)
# define YY_SYMBOL_PRINT(Title, Kind, Value, Location)
# define YY_STACK_PRINT(Bottom, Top)
# define YY_REDUCE_PRINT(Rule)
#endif /* !YYDEBUG */


/* YYINITDEPTH -- initial size of the parser's stacks.  */
#ifndef YYINITDEPTH
# define YYINITDEPTH 200
#endif

/* YYMAXDEPTH -- maximum size the stacks can grow to (effective only
   if the built-in stack extension method is used).

   Do not make this value too large; the results are undefined if
   YYSTACK_ALLOC_MAXIMUM < YYSTACK_BYTES (YYMAXDEPTH)
   evaluated with infinite-precision integer arithmetic.  */

#ifndef YYMAXDEPTH
# define YYMAXDEPTH 10000
#endif






/*-----------------------------------------------.
| Release the memory associated to this symbol.  |
`-----------------------------------------------*/

static void
yydestruct (const char *yymsg,
            yysymbol_kind_t yykind, YYSTYPE *yyvaluep, yyscan_t scanner, argBlock args, NSPredicate **predicate)
{
  YY_USE (yyvaluep);
  YY_USE (scanner);
  YY_USE (args);
  YY_USE (predicate);
  if (!yymsg)
    yymsg = "Deleting";
  YY_SYMBOL_PRINT (yymsg, yykind, yyvaluep, yylocationp);

  YY_IGNORE_MAYBE_UNINITIALIZED_BEGIN
  YY_USE (yykind);
  YY_IGNORE_MAYBE_UNINITIALIZED_END
}






/*----------.
| yyparse.  |
`----------*/

int
yyparse (yyscan_t scanner, argBlock args, NSPredicate **predicate)
{
/* Lookahead token kind.  */
int yychar;


/* The semantic value of the lookahead symbol.  */
/* Default value used for initialization, for pacifying older GCCs
   or non-GCC compilers.  */
YY_INITIAL_VALUE (static YYSTYPE yyval_default;)
YYSTYPE yylval YY_INITIAL_VALUE (= yyval_default);

    /* Number of syntax errors so far.  */
    int yynerrs = 0;

    yy_state_fast_t yystate = 0;
    /* Number of tokens to shift before error messages enabled.  */
    int yyerrstatus = 0;

    /* Refer to the stacks through separate pointers, to allow yyoverflow
       to reallocate them elsewhere.  */

    /* Their size.  */
    YYPTRDIFF_T yystacksize = YYINITDEPTH;

    /* The state stack: array, bottom, top.  */
    yy_state_t yyssa[YYINITDEPTH];
    yy_state_t *yyss = yyssa;
    yy_state_t *yyssp = yyss;

    /* The semantic value stack: array, bottom, top.  */
    YYSTYPE yyvsa[YYINITDEPTH];
    YYSTYPE *yyvs = yyvsa;
    YYSTYPE *yyvsp = yyvs;

  int yyn;
  /* The return value of yyparse.  */
  int yyresult;
  /* Lookahead symbol kind.  */
  yysymbol_kind_t yytoken = YYSYMBOL_YYEMPTY;
  /* The variables used to return semantic value and location from the
     action routines.  */
  YYSTYPE yyval;



#define YYPOPSTACK(N)   (yyvsp -= (N), yyssp -= (N))

  /* The number of symbols on the RHS of the reduced rule.
     Keep to zero when no symbol should be popped.  */
  int yylen = 0;

  YYDPRINTF ((stderr, "Starting parse\n"));

  yychar = YYEMPTY; /* Cause a token to be read.  */

  goto yysetstate;


/*------------------------------------------------------------.
| yynewstate -- push a new state, which is found in yystate.  |
`------------------------------------------------------------*/
yynewstate:
  /* In all cases, when you get here, the value and location stacks
     have just been pushed.  So pushing a state here evens the stacks.  */
  yyssp++;


/*--------------------------------------------------------------------.
| yysetstate -- set current state (the top of the stack) to yystate.  |
`--------------------------------------------------------------------*/
yysetstate:
  YYDPRINTF ((stderr, "Entering state %d\n", yystate));
  YY_ASSERT (0 <= yystate && yystate < YYNSTATES);
  YY_IGNORE_USELESS_CAST_BEGIN
  *yyssp = YY_CAST (yy_state_t, yystate);
  YY_IGNORE_USELESS_CAST_END
  YY_STACK_PRINT (yyss, yyssp);

  if (yyss + yystacksize - 1 <= yyssp)
#if !defined yyoverflow && !defined YYSTACK_RELOCATE
    YYNOMEM;
#else
    {
      /* Get the current used size of the three stacks, in elements.  */
      YYPTRDIFF_T yysize = yyssp - yyss + 1;

# if defined yyoverflow
      {
        /* Give user a chance to reallocate the stack.  Use copies of
           these so that the &'s don't force the real ones into
           memory.  */
        yy_state_t *yyss1 = yyss;
        YYSTYPE *yyvs1 = yyvs;

        /* Each stack pointer address is followed by the size of the
           data in use in that stack, in bytes.  This used to be a
           conditional around just the two extra args, but that might
           be undefined if yyoverflow is a macro.  */
        yyoverflow (YY_("memory exhausted"),
                    &yyss1, yysize * YYSIZEOF (*yyssp),
                    &yyvs1, yysize * YYSIZEOF (*yyvsp),
                    &yystacksize);
        yyss = yyss1;
        yyvs = yyvs1;
      }
# else /* defined YYSTACK_RELOCATE */
      /* Extend the stack our own way.  */
      if (YYMAXDEPTH <= yystacksize)
        YYNOMEM;
      yystacksize *= 2;
      if (YYMAXDEPTH < yystacksize)
        yystacksize = YYMAXDEPTH;

      {
        yy_state_t *yyss1 = yyss;
        union yyalloc *yyptr =
          YY_CAST (union yyalloc *,
                   YYSTACK_ALLOC (YY_CAST (YYSIZE_T, YYSTACK_BYTES (yystacksize))));
        if (! yyptr)
          YYNOMEM;
        YYSTACK_RELOCATE (yyss_alloc, yyss);
        YYSTACK_RELOCATE (yyvs_alloc, yyvs);
#  undef YYSTACK_RELOCATE
        if (yyss1 != yyssa)
          YYSTACK_FREE (yyss1);
      }
# endif

      yyssp = yyss + yysize - 1;
      yyvsp = yyvs + yysize - 1;

      YY_IGNORE_USELESS_CAST_BEGIN
      YYDPRINTF ((stderr, "Stack size increased to %ld\n",
                  YY_CAST (long, yystacksize)));
      YY_IGNORE_USELESS_CAST_END

      if (yyss + yystacksize - 1 <= yyssp)
        YYABORT;
    }
#endif /* !defined yyoverflow && !defined YYSTACK_RELOCATE */


  if (yystate == YYFINAL)
    YYACCEPT;

  goto yybackup;


/*-----------.
| yybackup.  |
`-----------*/
yybackup:
  /* Do appropriate processing given the current state.  Read a
     lookahead token if we need one and don't already have one.  */

  /* First try to decide what to do without reference to lookahead token.  */
  yyn = yypact[yystate];
  if (yypact_value_is_default (yyn))
    goto yydefault;

  /* Not known => get a lookahead token if don't already have one.  */

  /* YYCHAR is either empty, or end-of-input, or a valid lookahead.  */
  if (yychar == YYEMPTY)
    {
      YYDPRINTF ((stderr, "Reading a token\n"));
      yychar = yylex (&yylval, scanner);
    }

  if (yychar <= YYEOF)
    {
      yychar = YYEOF;
      yytoken = YYSYMBOL_YYEOF;
      YYDPRINTF ((stderr, "Now at end of input.\n"));
    }
  else if (yychar == YYerror)
    {
      /* The scanner already issued an error message, process directly
         to error recovery.  But do not keep the error token as
         lookahead, it is too special and may lead us to an endless
         loop in error recovery. */
      yychar = YYUNDEF;
      yytoken = YYSYMBOL_YYerror;
      goto yyerrlab1;
    }
  else
    {
      yytoken = YYTRANSLATE (yychar);
      YY_SYMBOL_PRINT ("Next token is", yytoken, &yylval, &yylloc);
    }

  /* If the proper action on seeing token YYTOKEN is to reduce or to
     detect an error, take that action.  */
  yyn += yytoken;
  if (yyn < 0 || YYLAST < yyn || yycheck[yyn] != yytoken)
    goto yydefault;
  yyn = yytable[yyn];
  if (yyn <= 0)
    {
      if (yytable_value_is_error (yyn))
        goto yyerrlab;
      yyn = -yyn;
      goto yyreduce;
    }

  /* Count tokens shifted since error; after three, turn off error
     status.  */
  if (yyerrstatus)
    yyerrstatus--;

  /* Shift the lookahead token.  */
  YY_SYMBOL_PRINT ("Shifting", yytoken, &yylval, &yylloc);
  yystate = yyn;
  YY_IGNORE_MAYBE_UNINITIALIZED_BEGIN
  *++yyvsp = yylval;
  YY_IGNORE_MAYBE_UNINITIALIZED_END

  /* Discard the shifted token.  */
  yychar = YYEMPTY;
  goto yynewstate;


/*-----------------------------------------------------------.
| yydefault -- do the default action for the current state.  |
`-----------------------------------------------------------*/
yydefault:
  yyn = yydefact[yystate];
  if (yyn == 0)
    goto yyerrlab;
  goto yyreduce;


/*-----------------------------.
| yyreduce -- do a reduction.  |
`-----------------------------*/
yyreduce:
  /* yyn is the number of a rule to reduce with.  */
  yylen = yyr2[yyn];

  /* If YYLEN is nonzero, implement the default value of the action:
     '$$ = $1'.

     Otherwise, the following line sets YYVAL to garbage.
     This behavior is undocumented and Bison
     users should not rely upon it.  Assigning to YYVAL
     unconditionally makes the parser a bit smaller, and it avoids a
     GCC warning that YYVAL may be used uninitialized.  */
  yyval = yyvsp[1-yylen];


  YY_REDUCE_PRINT (yyn);
  switch (yyn)
    {
  case 2: /* Start: Predicate  */
#line 226 "NSPredicateParser.ym"
            { *predicate = (yyvsp[0].predicate); }
#line 1405 "NSPredicateParser.tab.c"
    break;

  case 3: /* Predicate: ComparisonPredicate  */
#line 229 "NSPredicateParser.ym"
                          { (yyval.predicate) = (yyvsp[0].predicate); }
#line 1411 "NSPredicateParser.tab.c"
    break;

  case 4: /* Predicate: CompoundPredicate  */
#line 230 "NSPredicateParser.ym"
                          { (yyval.predicate) = (yyvsp[0].predicate); }
#line 1417 "NSPredicateParser.tab.c"
    break;

  case 5: /* Predicate: TRUE_PREDICATE  */
#line 231 "NSPredicateParser.ym"
                          { (yyval.predicate) = truePredicate; }
#line 1423 "NSPredicateParser.tab.c"
    break;

  case 6: /* Predicate: FALSE_PREDICATE  */
#line 232 "NSPredicateParser.ym"
                          { (yyval.predicate) = falsePredicate; }
#line 1429 "NSPredicateParser.tab.c"
    break;

  case 7: /* Predicate: LPAREN Predicate RPAREN  */
#line 233 "NSPredicateParser.ym"
                          { (yyval.predicate) = (yyvsp[-1].predicate); }
#line 1435 "NSPredicateParser.tab.c"
    break;

  case 8: /* CompoundPredicate: Predicate AND Predicate  */
#line 236 "NSPredicateParser.ym"
                          { (yyval.predicate) = [NSCompoundPredicate andPredicateWithSubpredicates:[NSArray arrayWithObjects:(yyvsp[-2].predicate), (yyvsp[0].predicate), nil]]; }
#line 1441 "NSPredicateParser.tab.c"
    break;

  case 9: /* CompoundPredicate: Predicate OR Predicate  */
#line 237 "NSPredicateParser.ym"
                          { (yyval.predicate) = [NSCompoundPredicate orPredicateWithSubpredicates:[NSArray arrayWithObjects:(yyvsp[-2].predicate), (yyvsp[0].predicate), nil]]; }
#line 1447 "NSPredicateParser.tab.c"
    break;

  case 10: /* CompoundPredicate: NOT Predicate  */
#line 238 "NSPredicateParser.ym"
                          { (yyval.predicate) = [NSCompoundPredicate notPredicateWithSubpredicate:(yyvsp[0].predicate)]; }
#line 1453 "NSPredicateParser.tab.c"
    break;

  case 11: /* ComparisonPredicate: UnqualifiedComparisonPredicate  */
#line 241 "NSPredicateParser.ym"
                                      { (yyval.predicate) = comparisonPredicate((yyvsp[0].comparison).lhs, (yyvsp[0].comparison).rhs, NSDirectPredicateModifier, (yyvsp[0].comparison).type, (yyvsp[0].comparison).options, (yyvsp[0].comparison).customSelector); }
#line 1459 "NSPredicateParser.tab.c"
    break;

  case 12: /* ComparisonPredicate: ANY UnqualifiedComparisonPredicate  */
#line 242 "NSPredicateParser.ym"
                                      { (yyval.predicate) = comparisonPredicate((yyvsp[0].comparison).lhs, (yyvsp[0].comparison).rhs, NSAnyPredicateModifier, (yyvsp[0].comparison).type, (yyvsp[0].comparison).options, (yyvsp[0].comparison).customSelector); }
#line 1465 "NSPredicateParser.tab.c"
    break;

  case 13: /* ComparisonPredicate: SOME UnqualifiedComparisonPredicate  */
#line 243 "NSPredicateParser.ym"
                                      { (yyval.predicate) = comparisonPredicate((yyvsp[0].comparison).lhs, (yyvsp[0].comparison).rhs, NSAnyPredicateModifier, (yyvsp[0].comparison).type, (yyvsp[0].comparison).options, (yyvsp[0].comparison).customSelector); }
#line 1471 "NSPredicateParser.tab.c"
    break;

  case 14: /* ComparisonPredicate: ALL UnqualifiedComparisonPredicate  */
#line 244 "NSPredicateParser.ym"
                                      { (yyval.predicate) = comparisonPredicate((yyvsp[0].comparison).lhs, (yyvsp[0].comparison).rhs, NSAllPredicateModifier, (yyvsp[0].comparison).type, (yyvsp[0].comparison).options, (yyvsp[0].comparison).customSelector); }
#line 1477 "NSPredicateParser.tab.c"
    break;

  case 15: /* ComparisonPredicate: NONE UnqualifiedComparisonPredicate  */
#line 245 "NSPredicateParser.ym"
                                      { (yyval.predicate) = [NSCompoundPredicate notPredicateWithSubpredicate:comparisonPredicate((yyvsp[0].comparison).lhs, (yyvsp[0].comparison).rhs, NSAnyPredicateModifier, (yyvsp[0].comparison).type, (yyvsp[0].comparison).options, (yyvsp[0].comparison).customSelector)]; }
#line 1483 "NSPredicateParser.tab.c"
    break;

  case 16: /* UnqualifiedComparisonPredicate: Expression Operator Expression  */
#line 248 "NSPredicateParser.ym"
                                 { (yyval.comparison).lhs = (yyvsp[-2].expression); (yyval.comparison).rhs = (yyvsp[0].expression); (yyval.comparison).type = (yyvsp[-1].operator).type; (yyval.comparison).options = (yyvsp[-1].operator).options; (yyval.comparison).customSelector = (yyvsp[-1].operator).customSelector; }
#line 1489 "NSPredicateParser.tab.c"
    break;

  case 17: /* Operator: BETWEEN  */
#line 251 "NSPredicateParser.ym"
                      { (yyval.operator).type = NSBetweenPredicateOperatorType; (yyval.operator).options = 0; (yyval.operator).customSelector = NULL; }
#line 1495 "NSPredicateParser.tab.c"
    break;

  case 18: /* Operator: OperatorWithOptions  */
#line 252 "NSPredicateParser.ym"
                      { (yyval.operator) = (yyvsp[0].operator); (yyval.operator).customSelector = NULL; }
#line 1501 "NSPredicateParser.tab.c"
    break;

  case 19: /* Operator: CUSTOM_SELECTOR  */
#line 253 "NSPredicateParser.ym"
                      { (yyval.operator).type = NSCustomSelectorPredicateOperatorType; (yyval.operator).options = 0; (yyval.operator).customSelector = NSSelectorFromString((yyvsp[0].string)); }
#line 1507 "NSPredicateParser.tab.c"
    break;

  case 20: /* OperatorWithOptions: OperatorType  */
#line 256 "NSPredicateParser.ym"
                                          { (yyval.operator).type = (yyvsp[0].operatorType); (yyval.operator).options = 0; (yyval.operator).customSelector = NULL; }
#line 1513 "NSPredicateParser.tab.c"
    break;

  case 21: /* OperatorWithOptions: OperatorType LSQUARE IDENTIFIER RSQUARE  */
#line 257 "NSPredicateParser.ym"
                                          { (yyval.operator).type = (yyvsp[-3].operatorType); (yyval.operator).options = parseComparisonOptions((yyvsp[-1].string)); (yyval.operator).customSelector = NULL; }
#line 1519 "NSPredicateParser.tab.c"
    break;

  case 22: /* OperatorType: EQUAL  */
#line 260 "NSPredicateParser.ym"
                        { (yyval.operatorType) = NSEqualToPredicateOperatorType; }
#line 1525 "NSPredicateParser.tab.c"
    break;

  case 23: /* OperatorType: NOT_EQUAL  */
#line 261 "NSPredicateParser.ym"
                        { (yyval.operatorType) = NSNotEqualToPredicateOperatorType; }
#line 1531 "NSPredicateParser.tab.c"
    break;

  case 24: /* OperatorType: LESS_THAN  */
#line 262 "NSPredicateParser.ym"
                        { (yyval.operatorType) = NSLessThanPredicateOperatorType; }
#line 1537 "NSPredicateParser.tab.c"
    break;

  case 25: /* OperatorType: GREATER_THAN  */
#line 263 "NSPredicateParser.ym"
                        { (yyval.operatorType) = NSGreaterThanPredicateOperatorType; }
#line 1543 "NSPredicateParser.tab.c"
    break;

  case 26: /* OperatorType: LESS_THAN_OR_EQUAL  */
#line 264 "NSPredicateParser.ym"
                        { (yyval.operatorType) = NSLessThanOrEqualToPredicateOperatorType; }
#line 1549 "NSPredicateParser.tab.c"
    break;

  case 27: /* OperatorType: GREATER_THAN_OR_EQUAL  */
#line 265 "NSPredicateParser.ym"
                        { (yyval.operatorType) = NSGreaterThanOrEqualToPredicateOperatorType; }
#line 1555 "NSPredicateParser.tab.c"
    break;

  case 28: /* OperatorType: CONTAINS  */
#line 266 "NSPredicateParser.ym"
                        { (yyval.operatorType) = NSContainsPredicateOperatorType; }
#line 1561 "NSPredicateParser.tab.c"
    break;

  case 29: /* OperatorType: IN  */
#line 267 "NSPredicateParser.ym"
                        { (yyval.operatorType) = NSInPredicateOperatorType; }
#line 1567 "NSPredicateParser.tab.c"
    break;

  case 30: /* OperatorType: BEGINS_WITH  */
#line 268 "NSPredicateParser.ym"
                        { (yyval.operatorType) = NSBeginsWithPredicateOperatorType; }
#line 1573 "NSPredicateParser.tab.c"
    break;

  case 31: /* OperatorType: ENDS_WITH  */
#line 269 "NSPredicateParser.ym"
                        { (yyval.operatorType) = NSEndsWithPredicateOperatorType; }
#line 1579 "NSPredicateParser.tab.c"
    break;

  case 32: /* OperatorType: LIKE  */
#line 270 "NSPredicateParser.ym"
                        { (yyval.operatorType) = NSLikePredicateOperatorType; }
#line 1585 "NSPredicateParser.tab.c"
    break;

  case 33: /* OperatorType: MATCHES  */
#line 271 "NSPredicateParser.ym"
                        { (yyval.operatorType) = NSMatchesPredicateOperatorType; }
#line 1591 "NSPredicateParser.tab.c"
    break;

  case 34: /* Expression: BinaryExpression  */
#line 274 "NSPredicateParser.ym"
                                          { (yyval.expression) = (yyvsp[0].expression); }
#line 1597 "NSPredicateParser.tab.c"
    break;

  case 35: /* Expression: IDENTIFIER LPAREN RPAREN  */
#line 275 "NSPredicateParser.ym"
                                          { (yyval.expression) = [[[NSFunctionExpression alloc] initWithSelector:selectorFromIdentifier((yyvsp[-2].string), 0) argumentArray:[NSArray array]] autorelease]; }
#line 1603 "NSPredicateParser.tab.c"
    break;

  case 36: /* Expression: IDENTIFIER LPAREN ExpressionList RPAREN  */
#line 276 "NSPredicateParser.ym"
                                          { (yyval.expression) = [[[NSFunctionExpression alloc] initWithSelector:selectorFromIdentifier((yyvsp[-3].string), [(yyvsp[-1].mutableArray) count]) argumentArray:(yyvsp[-1].mutableArray)] autorelease]; }
#line 1609 "NSPredicateParser.tab.c"
    break;

  case 37: /* Expression: CUSTOM_SELECTOR LPAREN RPAREN  */
#line 277 "NSPredicateParser.ym"
                                          { (yyval.expression) = [[[NSFunctionExpression alloc] initWithSelector:selectorFromIdentifier((yyvsp[-2].string), 0) argumentArray:[NSArray array]] autorelease]; }
#line 1615 "NSPredicateParser.tab.c"
    break;

  case 38: /* Expression: CUSTOM_SELECTOR LPAREN ExpressionList RPAREN  */
#line 278 "NSPredicateParser.ym"
                                               { (yyval.expression) = [[[NSFunctionExpression alloc] initWithSelector:selectorFromIdentifier((yyvsp[-3].string), [(yyvsp[-1].mutableArray) count]) argumentArray:(yyvsp[-1].mutableArray)] autorelease]; }
#line 1621 "NSPredicateParser.tab.c"
    break;

  case 39: /* Expression: SUBQUERY LPAREN Expression COMMA Variable COMMA Predicate RPAREN  */
#line 279 "NSPredicateParser.ym"
                                                                   { (yyval.expression) = [NSExpression expressionForSubquery:(yyvsp[-5].expression) usingIteratorVariable:(yyvsp[-3].string) predicate:(yyvsp[-1].predicate)]; }
#line 1627 "NSPredicateParser.tab.c"
    break;

  case 40: /* Expression: FUNCTION LPAREN RPAREN  */
#line 280 "NSPredicateParser.ym"
                                          { (yyval.expression) = targetFunction([NSArray array]); }
#line 1633 "NSPredicateParser.tab.c"
    break;

  case 41: /* Expression: FUNCTION LPAREN ExpressionList RPAREN  */
#line 281 "NSPredicateParser.ym"
                                          { (yyval.expression) = targetFunction((yyvsp[-1].mutableArray)); }
#line 1639 "NSPredicateParser.tab.c"
    break;

  case 42: /* Expression: TERNARY LPAREN Predicate COMMA Expression COMMA Expression RPAREN  */
#line 282 "NSPredicateParser.ym"
                                                                    { (yyval.expression) = [[[NSTernaryExpression alloc] initWithPredicate:(yyvsp[-5].predicate) trueExpression:(yyvsp[-3].expression) falseExpression:(yyvsp[-1].expression)] autorelease]; }
#line 1645 "NSPredicateParser.tab.c"
    break;

  case 43: /* Expression: CAST LPAREN ExpressionList RPAREN  */
#line 283 "NSPredicateParser.ym"
                                          { (yyval.expression) = castFunction((yyvsp[-1].mutableArray)); }
#line 1651 "NSPredicateParser.tab.c"
    break;

  case 44: /* Expression: Variable ASSIGN Expression  */
#line 284 "NSPredicateParser.ym"
                                          { (yyval.expression) = [[[NSVariableAssignmentExpression alloc] initWithAssignmentVariable:(yyvsp[-2].string) expression:(yyvsp[0].expression)] autorelease]; }
#line 1657 "NSPredicateParser.tab.c"
    break;

  case 45: /* Expression: KeypathExpression  */
#line 285 "NSPredicateParser.ym"
                                          { (yyval.expression) = (yyvsp[0].expression); }
#line 1663 "NSPredicateParser.tab.c"
    break;

  case 46: /* Expression: ValueExpression  */
#line 286 "NSPredicateParser.ym"
                                          { (yyval.expression) = (yyvsp[0].expression); }
#line 1669 "NSPredicateParser.tab.c"
    break;

  case 47: /* Expression: LPAREN Expression RPAREN  */
#line 287 "NSPredicateParser.ym"
                                          { (yyval.expression) = (yyvsp[-1].expression); }
#line 1675 "NSPredicateParser.tab.c"
    break;

  case 48: /* BinaryExpression: Expression POWER Expression  */
#line 290 "NSPredicateParser.ym"
                                   { (yyval.expression) = binaryFunc(raise_toPower_, (yyvsp[-2].expression), (yyvsp[0].expression)); }
#line 1681 "NSPredicateParser.tab.c"
    break;

  case 49: /* BinaryExpression: Expression TIMES Expression  */
#line 291 "NSPredicateParser.ym"
                                   { (yyval.expression) = binaryFunc(multiply_by_, (yyvsp[-2].expression), (yyvsp[0].expression)); }
#line 1687 "NSPredicateParser.tab.c"
    break;

  case 50: /* BinaryExpression: Expression DIVIDE Expression  */
#line 292 "NSPredicateParser.ym"
                                   { (yyval.expression) = binaryFunc(divide_by_, (yyvsp[-2].expression), (yyvsp[0].expression)); }
#line 1693 "NSPredicateParser.tab.c"
    break;

  case 51: /* BinaryExpression: Expression PLUS Expression  */
#line 293 "NSPredicateParser.ym"
                                   { (yyval.expression) = binaryFunc(add_to_, (yyvsp[-2].expression), (yyvsp[0].expression)); }
#line 1699 "NSPredicateParser.tab.c"
    break;

  case 52: /* BinaryExpression: Expression BITAND Expression  */
#line 294 "NSPredicateParser.ym"
                                   { (yyval.expression) = binaryFunc(bitwiseAnd_with_, (yyvsp[-2].expression), (yyvsp[0].expression)); }
#line 1705 "NSPredicateParser.tab.c"
    break;

  case 53: /* BinaryExpression: Expression BITOR Expression  */
#line 295 "NSPredicateParser.ym"
                                   { (yyval.expression) = binaryFunc(bitwiseOr_with_, (yyvsp[-2].expression), (yyvsp[0].expression)); }
#line 1711 "NSPredicateParser.tab.c"
    break;

  case 54: /* BinaryExpression: Expression BITXOR Expression  */
#line 296 "NSPredicateParser.ym"
                                   { (yyval.expression) = binaryFunc(bitwiseXor_with_, (yyvsp[-2].expression), (yyvsp[0].expression)); }
#line 1717 "NSPredicateParser.tab.c"
    break;

  case 55: /* BinaryExpression: Expression LSHIFT Expression  */
#line 297 "NSPredicateParser.ym"
                                   { (yyval.expression) = binaryFunc(leftshift_by_, (yyvsp[-2].expression), (yyvsp[0].expression)); }
#line 1723 "NSPredicateParser.tab.c"
    break;

  case 56: /* BinaryExpression: Expression RSHIFT Expression  */
#line 298 "NSPredicateParser.ym"
                                   { (yyval.expression) = binaryFunc(rightshift_by_, (yyvsp[-2].expression), (yyvsp[0].expression)); }
#line 1729 "NSPredicateParser.tab.c"
    break;

  case 57: /* BinaryExpression: Expression MINUS Expression  */
#line 299 "NSPredicateParser.ym"
                                   { (yyval.expression) = binaryFunc(from_subtract_, (yyvsp[-2].expression), (yyvsp[0].expression)); }
#line 1735 "NSPredicateParser.tab.c"
    break;

  case 58: /* BinaryExpression: MINUS Expression  */
#line 300 "NSPredicateParser.ym"
                                   { (yyval.expression) = negatedExpression((yyvsp[0].expression)); }
#line 1741 "NSPredicateParser.tab.c"
    break;

  case 59: /* BinaryExpression: TILDE Expression  */
#line 301 "NSPredicateParser.ym"
                                   { (yyval.expression) = [[[NSFunctionExpression alloc] initWithSelector:onesComplement_ argumentArray:[NSArray arrayWithObject:(yyvsp[0].expression)]] autorelease]; }
#line 1747 "NSPredicateParser.tab.c"
    break;

  case 60: /* BinaryExpression: Expression LSQUARE Index RSQUARE  */
#line 302 "NSPredicateParser.ym"
                                   { (yyval.expression) = binaryFunc(objectFrom_withIndex_, (yyvsp[-3].expression), (yyvsp[-1].expression)); }
#line 1753 "NSPredicateParser.tab.c"
    break;

  case 61: /* Index: Expression  */
#line 305 "NSPredicateParser.ym"
             { (yyval.expression) = (yyvsp[0].expression); }
#line 1759 "NSPredicateParser.tab.c"
    break;

  case 62: /* KeypathExpression: IDENTIFIER  */
#line 308 "NSPredicateParser.ym"
                               { (yyval.expression) = [NSExpression expressionForKeyPath:(yyvsp[0].string)]; }
#line 1765 "NSPredicateParser.tab.c"
    break;

  case 63: /* KeypathExpression: AT IDENTIFIER  */
#line 309 "NSPredicateParser.ym"
                               { (yyval.expression) = [NSExpression expressionForKeyPath:[(yyvsp[-1].string) stringByAppendingString:(yyvsp[0].string)]]; }
#line 1771 "NSPredicateParser.tab.c"
    break;

  case 64: /* KeypathExpression: Expression PERIOD Expression  */
#line 310 "NSPredicateParser.ym"
                               { (yyval.expression) = concatKeypathExpressions((yyvsp[-2].expression), (yyvsp[0].expression)); }
#line 1777 "NSPredicateParser.tab.c"
    break;

  case 65: /* ValueExpression: STRING  */
#line 313 "NSPredicateParser.ym"
                               { (yyval.expression) = [[[NSConstantValueExpression alloc] initWithObject:(yyvsp[0].string)] autorelease]; }
#line 1783 "NSPredicateParser.tab.c"
    break;

  case 66: /* ValueExpression: NUMBER  */
#line 314 "NSPredicateParser.ym"
                               { (yyval.expression) = [[[NSConstantValueExpression alloc] initWithObject:(yyvsp[0].number)] autorelease]; }
#line 1789 "NSPredicateParser.tab.c"
    break;

  case 67: /* ValueExpression: PERCENT Format  */
#line 315 "NSPredicateParser.ym"
                               { (yyval.expression) = (yyvsp[0].expression); }
#line 1795 "NSPredicateParser.tab.c"
    break;

  case 68: /* ValueExpression: Variable  */
#line 316 "NSPredicateParser.ym"
                               { (yyval.expression) = [[[NSVariableExpression alloc] initWithObject:(yyvsp[0].string)] autorelease]; }
#line 1801 "NSPredicateParser.tab.c"
    break;

  case 69: /* ValueExpression: NULL_TOK  */
#line 317 "NSPredicateParser.ym"
                               { (yyval.expression) = nullExpression; }
#line 1807 "NSPredicateParser.tab.c"
    break;

  case 70: /* ValueExpression: TRUE_TOK  */
#line 318 "NSPredicateParser.ym"
                               { (yyval.expression) = yesExpression; }
#line 1813 "NSPredicateParser.tab.c"
    break;

  case 71: /* ValueExpression: FALSE_TOK  */
#line 319 "NSPredicateParser.ym"
                               { (yyval.expression) = noExpression; }
#line 1819 "NSPredicateParser.tab.c"
    break;

  case 72: /* ValueExpression: SELF  */
#line 320 "NSPredicateParser.ym"
                               { (yyval.expression) = selfExpression; }
#line 1825 "NSPredicateParser.tab.c"
    break;

  case 73: /* ValueExpression: FIRST  */
#line 321 "NSPredicateParser.ym"
                               { (yyval.expression) = firstExpression; }
#line 1831 "NSPredicateParser.tab.c"
    break;

  case 74: /* ValueExpression: LAST  */
#line 322 "NSPredicateParser.ym"
                               { (yyval.expression) = lastExpression; }
#line 1837 "NSPredicateParser.tab.c"
    break;

  case 75: /* ValueExpression: SIZE  */
#line 323 "NSPredicateParser.ym"
                               { (yyval.expression) = sizeExpression; }
#line 1843 "NSPredicateParser.tab.c"
    break;

  case 76: /* ValueExpression: LCURLY RCURLY  */
#line 324 "NSPredicateParser.ym"
                               { (yyval.expression) = [[[NSAggregateExpression alloc] initWithCollection:[NSArray array]] autorelease]; }
#line 1849 "NSPredicateParser.tab.c"
    break;

  case 77: /* ValueExpression: LCURLY ExpressionList RCURLY  */
#line 325 "NSPredicateParser.ym"
                               { (yyval.expression) = [[[NSAggregateExpression alloc] initWithCollection:(yyvsp[-1].mutableArray)] autorelease]; }
#line 1855 "NSPredicateParser.tab.c"
    break;

  case 78: /* ExpressionList: Expression  */
#line 328 "NSPredicateParser.ym"
                                  { (yyval.mutableArray) = [NSMutableArray arrayWithObject:(yyvsp[0].expression)]; }
#line 1861 "NSPredicateParser.tab.c"
    break;

  case 79: /* ExpressionList: ExpressionList COMMA Expression  */
#line 329 "NSPredicateParser.ym"
                                  { [(yyvsp[-2].mutableArray) addObject:(yyvsp[0].expression)]; (yyval.mutableArray) = (yyvsp[-2].mutableArray); }
#line 1867 "NSPredicateParser.tab.c"
    break;

  case 80: /* Format: AT  */
#line 332 "NSPredicateParser.ym"
             { (yyval.expression) = coerceObjectToExpression(args, (yyvsp[0].string)); }
#line 1873 "NSPredicateParser.tab.c"
    break;

  case 81: /* Format: IDENTIFIER  */
#line 333 "NSPredicateParser.ym"
             { (yyval.expression) = coerceObjectToExpression(args, (yyvsp[0].string)); }
#line 1879 "NSPredicateParser.tab.c"
    break;

  case 82: /* Variable: DOLLAR IDENTIFIER  */
#line 336 "NSPredicateParser.ym"
                    { (yyval.string) = (yyvsp[0].string); }
#line 1885 "NSPredicateParser.tab.c"
    break;


#line 1889 "NSPredicateParser.tab.c"

      default: break;
    }
  /* User semantic actions sometimes alter yychar, and that requires
     that yytoken be updated with the new translation.  We take the
     approach of translating immediately before every use of yytoken.
     One alternative is translating here after every semantic action,
     but that translation would be missed if the semantic action invokes
     YYABORT, YYACCEPT, or YYERROR immediately after altering yychar or
     if it invokes YYBACKUP.  In the case of YYABORT or YYACCEPT, an
     incorrect destructor might then be invoked immediately.  In the
     case of YYERROR or YYBACKUP, subsequent parser actions might lead
     to an incorrect destructor call or verbose syntax error message
     before the lookahead is translated.  */
  YY_SYMBOL_PRINT ("-> $$ =", YY_CAST (yysymbol_kind_t, yyr1[yyn]), &yyval, &yyloc);

  YYPOPSTACK (yylen);
  yylen = 0;

  *++yyvsp = yyval;

  /* Now 'shift' the result of the reduction.  Determine what state
     that goes to, based on the state we popped back to and the rule
     number reduced by.  */
  {
    const int yylhs = yyr1[yyn] - YYNTOKENS;
    const int yyi = yypgoto[yylhs] + *yyssp;
    yystate = (0 <= yyi && yyi <= YYLAST && yycheck[yyi] == *yyssp
               ? yytable[yyi]
               : yydefgoto[yylhs]);
  }

  goto yynewstate;


/*--------------------------------------.
| yyerrlab -- here on detecting error.  |
`--------------------------------------*/
yyerrlab:
  /* Make sure we have latest lookahead translation.  See comments at
     user semantic actions for why this is necessary.  */
  yytoken = yychar == YYEMPTY ? YYSYMBOL_YYEMPTY : YYTRANSLATE (yychar);
  /* If not already recovering from an error, report this error.  */
  if (!yyerrstatus)
    {
      ++yynerrs;
      yyerror (scanner, args, predicate, YY_("syntax error"));
    }

  if (yyerrstatus == 3)
    {
      /* If just tried and failed to reuse lookahead token after an
         error, discard it.  */

      if (yychar <= YYEOF)
        {
          /* Return failure if at end of input.  */
          if (yychar == YYEOF)
            YYABORT;
        }
      else
        {
          yydestruct ("Error: discarding",
                      yytoken, &yylval, scanner, args, predicate);
          yychar = YYEMPTY;
        }
    }

  /* Else will try to reuse lookahead token after shifting the error
     token.  */
  goto yyerrlab1;


/*---------------------------------------------------.
| yyerrorlab -- error raised explicitly by YYERROR.  |
`---------------------------------------------------*/
yyerrorlab:
  /* Pacify compilers when the user code never invokes YYERROR and the
     label yyerrorlab therefore never appears in user code.  */
  if (0)
    YYERROR;
  ++yynerrs;

  /* Do not reclaim the symbols of the rule whose action triggered
     this YYERROR.  */
  YYPOPSTACK (yylen);
  yylen = 0;
  YY_STACK_PRINT (yyss, yyssp);
  yystate = *yyssp;
  goto yyerrlab1;


/*-------------------------------------------------------------.
| yyerrlab1 -- common code for both syntax error and YYERROR.  |
`-------------------------------------------------------------*/
yyerrlab1:
  yyerrstatus = 3;      /* Each real token shifted decrements this.  */

  /* Pop stack until we find a state that shifts the error token.  */
  for (;;)
    {
      yyn = yypact[yystate];
      if (!yypact_value_is_default (yyn))
        {
          yyn += YYSYMBOL_YYerror;
          if (0 <= yyn && yyn <= YYLAST && yycheck[yyn] == YYSYMBOL_YYerror)
            {
              yyn = yytable[yyn];
              if (0 < yyn)
                break;
            }
        }

      /* Pop the current state because it cannot handle the error token.  */
      if (yyssp == yyss)
        YYABORT;


      yydestruct ("Error: popping",
                  YY_ACCESSING_SYMBOL (yystate), yyvsp, scanner, args, predicate);
      YYPOPSTACK (1);
      yystate = *yyssp;
      YY_STACK_PRINT (yyss, yyssp);
    }

  YY_IGNORE_MAYBE_UNINITIALIZED_BEGIN
  *++yyvsp = yylval;
  YY_IGNORE_MAYBE_UNINITIALIZED_END


  /* Shift the error token.  */
  YY_SYMBOL_PRINT ("Shifting", YY_ACCESSING_SYMBOL (yyn), yyvsp, yylsp);

  yystate = yyn;
  goto yynewstate;


/*-------------------------------------.
| yyacceptlab -- YYACCEPT comes here.  |
`-------------------------------------*/
yyacceptlab:
  yyresult = 0;
  goto yyreturnlab;


/*-----------------------------------.
| yyabortlab -- YYABORT comes here.  |
`-----------------------------------*/
yyabortlab:
  yyresult = 1;
  goto yyreturnlab;


/*-----------------------------------------------------------.
| yyexhaustedlab -- YYNOMEM (memory exhaustion) comes here.  |
`-----------------------------------------------------------*/
yyexhaustedlab:
  yyerror (scanner, args, predicate, YY_("memory exhausted"));
  yyresult = 2;
  goto yyreturnlab;


/*----------------------------------------------------------.
| yyreturnlab -- parsing is finished, clean up and return.  |
`----------------------------------------------------------*/
yyreturnlab:
  if (yychar != YYEMPTY)
    {
      /* Make sure we have latest lookahead translation.  See comments at
         user semantic actions for why this is necessary.  */
      yytoken = YYTRANSLATE (yychar);
      yydestruct ("Cleanup: discarding lookahead",
                  yytoken, &yylval, scanner, args, predicate);
    }
  /* Do not reclaim the symbols of the rule whose action triggered
     this YYABORT or YYACCEPT.  */
  YYPOPSTACK (yylen);
  YY_STACK_PRINT (yyss, yyssp);
  while (yyssp != yyss)
    {
      yydestruct ("Cleanup: popping",
                  YY_ACCESSING_SYMBOL (+*yyssp), yyvsp, scanner, args, predicate);
      YYPOPSTACK (1);
    }
#ifndef yyoverflow
  if (yyss != yyssa)
    YYSTACK_FREE (yyss);
#endif

  return yyresult;
}

#line 338 "NSPredicateParser.ym"


#pragma clang diagnostic pop

static NSPredicate *comparisonPredicate(NSExpression *lhs, NSExpression *rhs, NSComparisonPredicateModifier modifier, NSPredicateOperatorType type, NSComparisonPredicateOptions options, SEL customSelector)
{
    if (type == NSCustomSelectorPredicateOperatorType)
    {
        NSPredicateOperator *predicateOperator = [NSPredicateOperator operatorWithCustomSelector:customSelector modifier:modifier];
        return [NSComparisonPredicate predicateWithPredicateOperator:predicateOperator leftExpression:lhs rightExpression:rhs];
    }

    return [NSComparisonPredicate predicateWithLeftExpression:lhs rightExpression:rhs modifier:modifier type:type options:options];
}

static NSFunctionExpression *binaryFunc(SEL selector, NSExpression *lhs, NSExpression *rhs)
{
    return [[[NSFunctionExpression alloc] initWithSelector:selector argumentArray:[NSArray arrayWithObjects:lhs, rhs, nil]] autorelease];
}

// macOS makes a constant of the minus sign and a number, with 64-bit overflow: -9223372036854775809 is positive.
static NSExpression *negatedExpression(NSExpression *operand)
{
    id value = [operand expressionType] == NSConstantValueExpressionType ? [operand constantValue] : nil;
    if (![value isNSNumber__])
    {
        return binaryFunc(from_subtract_, zeroExpression, operand);
    }
    NSNumber *negated = CFNumberIsFloatType((CFNumberRef)value) ?
        [NSNumber numberWithDouble:0 - [value doubleValue]] :
        [NSNumber numberWithLongLong:(long long)(0 - [value unsignedLongLongValue])];
    return [[[NSConstantValueExpression alloc] initWithObject:negated] autorelease];
}

// FUNCTION(target, 'selector', arguments...)
static NSExpression *targetFunction(NSArray *arguments)
{
    if ([arguments count] < 2)
    {
        [NSException raise:NSInvalidArgumentException format:@"FUNCTION needs a target and a selector, not %@", arguments];
        return nil;
    }
    NSExpression *selector = [arguments objectAtIndex:1];
    if ([selector expressionType] != NSConstantValueExpressionType || ![[selector constantValue] isNSString__])
    {
        [NSException raise:NSInvalidArgumentException format:@"The selector of FUNCTION has to be a string, not %@", selector];
        return nil;
    }
    NSArray *rest = [arguments subarrayWithRange:NSMakeRange(2, [arguments count] - 2)];
    return [[[NSFunctionExpression alloc] initWithTarget:[arguments objectAtIndex:0] selectorName:[selector constantValue] arguments:rest] autorelease];
}

// CAST(value, 'type'). macOS makes a date of a number at once.
static NSExpression *castFunction(NSArray *arguments)
{
    if ([arguments count] != 2)
    {
        [NSException raise:NSInternalInconsistencyException format:@"CAST needs a value and a type"];
        return nil;
    }
    NSExpression *value = [arguments objectAtIndex:0], *type = [arguments objectAtIndex:1];
    if ([value expressionType] == NSConstantValueExpressionType && [[value constantValue] isNSNumber__] &&
        [type expressionType] == NSConstantValueExpressionType && [[type constantValue] isEqual:@"NSDate"])
    {
        NSDate *date = [NSDate dateWithTimeIntervalSinceReferenceDate:[[value constantValue] doubleValue]];
        return [[[NSConstantValueExpression alloc] initWithObject:date] autorelease];
    }
    return binaryFunc(@selector(castObject:toType:), value, type);
}

static NSExpression *concatKeypathExpressions(NSExpression *lhs, NSExpression *rhs)
{
    if ([rhs isKindOfClass:[NSSymbolicExpression class]])
    {
        return [[[NSKeyPathExpression alloc] initWithOperand:lhs andKeyPath:rhs] autorelease];
    }

    NSExpression *operand = lhs;
    NSString *keyPath = [rhs keyPath];

    if ([lhs isKindOfClass:[NSSelfExpression class]])
    {
        operand = nil;
    }
    else if ([lhs isKindOfClass:[NSKeyPathExpression class]])
    {
        // Extend an existing key path; it keeps its own operand (self, or e.g. a variable).
        operand = [lhs operand];
        keyPath = [NSString stringWithFormat:@"%@.%@", [[(NSKeyPathExpression *)lhs pathExpression] keyPath], keyPath];
        if ([operand isKindOfClass:[NSSelfExpression class]])
        {
            operand = nil;
        }
    }

    if (operand == nil)
    {
        return [NSExpression expressionForKeyPath:keyPath];
    }

    // Any other left side (variable, function, constant, ...) is the operand the key path applies to.
    NSExpression *pathExpression = [NSExpression _newKeyPathExpressionForString:keyPath];
    NSExpression *result = [[[NSKeyPathExpression alloc] initWithOperand:operand andKeyPath:pathExpression] autorelease];
    [pathExpression release];
    return result;
}

static SEL selectorFromIdentifier(NSString *name, NSUInteger argumentCount)
{
    static NSSet *legalNames;
    static __CFOnceToken once;
    CF_ONCE_BEGIN(once)
        // The functions of +[_NSPredicateUtilities] usable in a format string. Those with one argument
        // may leave out the colon. macOS 26.7.3 takes all of them by their full names.
        legalNames = [[NSSet alloc] initWithObjects: @"abs:", @"average:", @"ceiling:", @"count:",
                      @"exp:", @"floor:", @"ln:", @"log:", @"lowercase:", @"max:", @"median:",
                      @"min:", @"mode:", @"noindex:", @"now", @"onesComplement:", @"random",
                      @"randomn:", @"sqrt:", @"stddev:", @"sum:", @"trunc:", @"uppercase:",
                      @"add:to:", @"bitwiseAnd:with:", @"bitwiseOr:with:", @"bitwiseXor:with:",
                      @"castObject:toType:", @"distanceToLocation:fromLocation:", @"divide:by:",
                      @"from:subtract:", @"leftshift:by:", @"modulus:by:", @"multiply:by:",
                      @"objectFrom:withIndex:", @"raise:toPower:", @"rightshift:by:", nil];
    CF_ONCE_END(once);

    if (argumentCount > 0 && ![name hasSuffix:@":"])
    {
        name = [name stringByAppendingString:@":"];
    }

    if (![legalNames member:name])
    {
        [NSException raise:NSInvalidArgumentException format:@"Illegal function name '%@' when parsing expression", name];
    }

    return NSSelectorFromString(name);
}

static __thread NSString *currentFormat;

void predicate_error(yyscan_t scanner, argBlock args, NSPredicate **predicate, const char *error)
{
    _parsePredicateError(error);
}

void _parsePredicateError(const char *error)
{
    NSString *reason = [NSString stringWithFormat:@"Unable to parse the format string \"%@\"", currentFormat ?: @""];
    NSDictionary *info = [NSDictionary dictionaryWithObject:[NSString stringWithUTF8String:error]
                                                     forKey:@"_NSPredicateParserErrorDescription"];
    [[NSException exceptionWithName:NSInvalidArgumentException reason:reason userInfo:info] raise];
}

static NSPredicate *parsePredicate(NSString *format, argBlock args)
{
    static __CFOnceToken once;
    CF_ONCE_BEGIN(once)
        truePredicate = [NSTruePredicate defaultInstance];
        falsePredicate = [NSFalsePredicate defaultInstance];

        zeroExpression = [[NSConstantValueExpression alloc] initWithObject:[NSNumber numberWithInt:0]];
        nullExpression = [[NSConstantValueExpression alloc] initWithObject:nil];
        yesExpression = [[NSConstantValueExpression alloc] initWithObject:[NSNumber numberWithBool:YES]];
        noExpression = [[NSConstantValueExpression alloc] initWithObject:[NSNumber numberWithBool:NO]];

        firstExpression = [[NSSymbolicExpression alloc] initWithString:@"FIRST"];
        lastExpression = [[NSSymbolicExpression alloc] initWithString:@"LAST"];
        sizeExpression = [[NSSymbolicExpression alloc] initWithString:@"SIZE"];

        selfExpression = [NSSelfExpression defaultInstance];

        add_to_ = sel_registerName("add:to:");
        bitwiseAnd_with_ = sel_registerName("bitwiseAnd:with:");
        bitwiseOr_with_ = sel_registerName("bitwiseOr:with:");
        bitwiseXor_with_ = sel_registerName("bitwiseXor:with:");
        leftshift_by_ = sel_registerName("leftshift:by:");
        rightshift_by_ = sel_registerName("rightshift:by:");
        onesComplement_ = sel_registerName("onesComplement:");
        from_subtract_ = sel_registerName("from:subtract:");
        multiply_by_ = sel_registerName("multiply:by:");
        divide_by_ = sel_registerName("divide:by:");
        raise_toPower_ = sel_registerName("raise:toPower:");
        objectFrom_withIndex_ = sel_registerName("objectFrom:withIndex:");
    CF_ONCE_END(once);

    const char *formatBytes = [format UTF8String];

    yyscan_t lexer;
    YY_BUFFER_STATE state;
    _predicate_lexer_create(formatBytes, &lexer, &state);

    NSPredicate *predicate = nil;
    NSString *previousFormat = currentFormat;
    currentFormat = format;
    @try {
        predicate_parse(lexer, args, &predicate);
    } @finally {
        currentFormat = previousFormat;
        _predicate_lexer_destroy(lexer, state);
    }

    return predicate;
}

static NSComparisonPredicateOptions parseComparisonOptions(NSString *optionString)
{
    optionString = [optionString lowercaseString];

    NSComparisonPredicateOptions options = 0;

    if ([optionString rangeOfString:@"c"].location != NSNotFound)
    {
        options |= NSCaseInsensitivePredicateOption;
    }
    if ([optionString rangeOfString:@"d"].location != NSNotFound)
    {
        options |= NSDiacriticInsensitivePredicateOption;
    }
    if ([optionString rangeOfString:@"n"].location != NSNotFound)
    {
        options |= NSNormalizedPredicateOption;
    }
    if ([optionString rangeOfString:@"l"].location != NSNotFound)
    {
        options |= NSLocaleSensitivePredicateOption;
    }

    return options;
}

// The printf-style conversions a predicate format takes besides %@ and %K: a length modifier (hh, h, l, ll, q, L)
// and a conversion character. Integers become NSNumbers (signed ones of the width the modifier gives, unsigned ones
// as long long except for h and hh), floating point ones doubles, %c and %C character codes, %s a string from a C
// string and %p an NSValue holding the pointer, as on macOS.
typedef enum {
    PredicateFormatInvalid,
    PredicateFormatInt, PredicateFormatShort, PredicateFormatChar, PredicateFormatLong, PredicateFormatLongLong,
    PredicateFormatUnsigned, PredicateFormatUnsignedShort, PredicateFormatUnsignedChar, PredicateFormatUnsignedLong,
    PredicateFormatUnsignedLongLong,
    PredicateFormatDouble, PredicateFormatLongDouble,
    PredicateFormatCharacter, PredicateFormatUnichar, PredicateFormatCString, PredicateFormatPointer,
} PredicateFormatValueKind;

static PredicateFormatValueKind predicateFormatValueKind(NSString *formatType)
{
    const char *type = [formatType UTF8String];
    size_t length = type ? strlen(type) : 0;
    if (length == 0)
    {
        return PredicateFormatInvalid;
    }
    char conversion = type[length - 1];
    size_t modifierLength = length - 1;
    enum { none, hh, h, l, ll, L } modifier;
    if (modifierLength == 0)
        modifier = none;
    else if (modifierLength == 1 && type[0] == 'h')
        modifier = h;
    else if (modifierLength == 2 && type[0] == 'h' && type[1] == 'h')
        modifier = hh;
    else if (modifierLength == 1 && type[0] == 'l')
        modifier = l;
    else if ((modifierLength == 2 && type[0] == 'l' && type[1] == 'l') || (modifierLength == 1 && type[0] == 'q'))
        modifier = ll;
    else if (modifierLength == 1 && type[0] == 'L')
        modifier = L;
    else
        return PredicateFormatInvalid;

    switch (conversion)
    {
        case 'd': case 'i':
            switch (modifier)
            {
                case none: return PredicateFormatInt;
                case h: return PredicateFormatShort;
                case hh: return PredicateFormatChar;
                case l: return PredicateFormatLong;
                case ll: return PredicateFormatLongLong;
                default: return PredicateFormatInvalid;
            }
        case 'u': case 'x': case 'X': case 'o':
            switch (modifier)
            {
                case none: return PredicateFormatUnsigned;
                case h: return PredicateFormatUnsignedShort;
                case hh: return PredicateFormatUnsignedChar;
                case l: return PredicateFormatUnsignedLong;
                case ll: return PredicateFormatUnsignedLongLong;
                default: return PredicateFormatInvalid;
            }
        case 'f': case 'F': case 'e': case 'E': case 'g': case 'G': case 'a': case 'A':
            switch (modifier)
            {
                case none: case l: return PredicateFormatDouble;
                case L: return PredicateFormatLongDouble;
                default: return PredicateFormatInvalid;
            }
        case 'c':
            return modifier == none ? PredicateFormatCharacter : PredicateFormatInvalid;
        case 'C':
            return modifier == none ? PredicateFormatUnichar : PredicateFormatInvalid;
        case 's':
            return modifier == none ? PredicateFormatCString : PredicateFormatInvalid;
        case 'p':
            return modifier == none ? PredicateFormatPointer : PredicateFormatInvalid;
        default:
            return PredicateFormatInvalid;
    }
}

// The next argument of a format type from the variable arguments, nil for a format type that takes none.
static id nextPredicateFormatArgument(va_list *arguments, NSString *formatType)
{
    if ([formatType isEqualToString:@"@"] || [formatType isEqualToString:@"K"])
    {
        return va_arg(*arguments, id);
    }
    switch (predicateFormatValueKind(formatType))
    {
        case PredicateFormatInt: return [NSNumber numberWithInt:va_arg(*arguments, int)];
        case PredicateFormatShort: return [NSNumber numberWithShort:(short)va_arg(*arguments, int)];
        case PredicateFormatChar: return [NSNumber numberWithChar:(char)va_arg(*arguments, int)];
        case PredicateFormatLong: return [NSNumber numberWithLong:va_arg(*arguments, long)];
        case PredicateFormatLongLong: return [NSNumber numberWithLongLong:va_arg(*arguments, long long)];
        case PredicateFormatUnsigned: return [NSNumber numberWithLongLong:va_arg(*arguments, unsigned int)];
        case PredicateFormatUnsignedShort: return [NSNumber numberWithInt:(unsigned short)va_arg(*arguments, int)];
        case PredicateFormatUnsignedChar: return [NSNumber numberWithInt:(unsigned char)va_arg(*arguments, int)];
        case PredicateFormatUnsignedLong: return [NSNumber numberWithUnsignedLong:va_arg(*arguments, unsigned long)];
        case PredicateFormatUnsignedLongLong: return [NSNumber numberWithUnsignedLongLong:va_arg(*arguments, unsigned long long)];
        case PredicateFormatDouble: return [NSNumber numberWithDouble:va_arg(*arguments, double)];
        case PredicateFormatLongDouble: return [NSNumber numberWithDouble:(double)va_arg(*arguments, long double)];
        case PredicateFormatCharacter: return [NSNumber numberWithChar:(char)va_arg(*arguments, int)];
        case PredicateFormatUnichar: return [NSNumber numberWithShort:(short)va_arg(*arguments, int)];
        case PredicateFormatCString:
        {
            const char *string = va_arg(*arguments, const char *);
            return string ? [NSString stringWithUTF8String:string] : nil;
        }
        case PredicateFormatPointer: return [NSValue valueWithPointer:va_arg(*arguments, void *)];
        case PredicateFormatInvalid: break;
    }
    return nil;
}

static NSExpression *coerceObjectToExpression(argBlock args, NSString *formatType)
{
    id object = args(formatType);

    if ([formatType isEqualToString:@"@"] || predicateFormatValueKind(formatType) != PredicateFormatInvalid)
    {
        return [[[NSConstantValueExpression alloc] initWithObject:object] autorelease];
    }
    if ([formatType isEqualToString:@"K"])
    {
        if (![object isNSString__])
        {
            [NSException raise:NSInvalidArgumentException format:@"Tried to substitute non-string %@ into predicate format", object];
            return nil;
        }
        return [NSExpression expressionForKeyPath:object];
    }

    [NSException raise:NSInvalidArgumentException format:@"Invalid predicate format type %@", formatType];
    return nil;
}

#if __BLOCKS__
NSPredicate *_parsePredicateArray(NSString *format, NSArray *args)
{
    NSEnumerator *argEnumerator = [args objectEnumerator];

    return parsePredicate(format, ^NSExpression *(NSString *formatType) {
        return [argEnumerator nextObject];
    });
}

NSPredicate *_parsePredicateVarArgs(NSString *format, va_list originalArgs)
{
    __block struct { va_list va_list; } args;
    va_copy(args.va_list, originalArgs);
    __block BOOL done = NO;

    NSPredicate *res = parsePredicate(format, ^ id (NSString *formatType) {
        if (done)
        {
            return nil;
        }
        id object = nextPredicateFormatArgument(&args.va_list, formatType);
        if (object == nil)
        {
            done = YES;
        }
        return object;
    });

    va_end(args.va_list);
    return res;
}
#else
static id nextArrayArgument(void *context, NSString *formatType)
{
    return [(NSEnumerator *)context nextObject];
}

NSPredicate *_parsePredicateArray(NSString *format, NSArray *argumentArray)
{
    NSEnumerator *argEnumerator = [argumentArray objectEnumerator];
    struct _PredicateArguments arguments = { nextArrayArgument, argEnumerator };
    return parsePredicate(format, &arguments);
}

struct VarArgsContext {
    va_list va_list;
    BOOL done;
};

static id nextVarArgument(void *context, NSString *formatType)
{
    struct VarArgsContext *args = (struct VarArgsContext *)context;
    if (args->done)
    {
        return nil;
    }
    id object = nextPredicateFormatArgument(&args->va_list, formatType);
    if (object == nil)
    {
        args->done = YES;
    }
    return object;
}

NSPredicate *_parsePredicateVarArgs(NSString *format, va_list originalArgs)
{
    struct VarArgsContext context;
    va_copy(context.va_list, originalArgs);
    context.done = NO;
    struct _PredicateArguments arguments = { nextVarArgument, &context };
    NSPredicate *res = parsePredicate(format, &arguments);
    va_end(context.va_list);
    return res;
}
#endif /* __BLOCKS__ */
